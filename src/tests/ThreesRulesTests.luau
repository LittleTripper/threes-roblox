--!strict
--[[
	Tests for ThreesRules and ThreesBot.

		local report = require(game.ServerStorage.ThreesTests.ThreesRulesTests)()
		print(report.passed, report.failed, report.failures)

	Run from the Studio command bar. It lives in ServerStorage, so it is never sent to players.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Bot = require(shared.ThreesBot)
local Rules = require(shared.ThreesRules)
local Types = require(shared.Types)

type Card = Types.Card
type GameState = Types.GameState
type GameEvent = Types.GameEvent

export type Report = {
	passed: number,
	failed: number,
	failures: { string },
	stats: { games: number, averageTurns: number, maxTurns: number },
}

-- One seat in a hand-built position. A rank of `false` in downs is an empty slot.
type SeatSpec = { hand: { number }?, ups: { number }?, downs: { number | false }? }
type PositionSpec = {
	players: { SeatSpec },
	pile: { number }?,
	draw: { number }?,
	turn: number?,
	config: { [string]: any }?,
}

local function makeRng(seed: number): Types.Rng
	local random = Random.new(seed)
	return function(n: number): number
		return random:NextInteger(1, n)
	end
end

return function(): Report
	local report: Report =
		{ passed = 0, failed = 0, failures = {}, stats = { games = 0, averageTurns = 0, maxTurns = 0 } }

	local function test(name: string, fn: () -> ())
		local ok, err = pcall(fn :: () -> ...any)
		if ok then
			report.passed += 1
		else
			report.failed += 1
			table.insert(report.failures, name .. ": " .. tostring(err))
		end
	end

	local function expect(condition: any, message: string?)
		if not condition then
			error(message or "expectation failed", 2)
		end
	end

	local nextId = 0
	local function card(rank: number): Card
		nextId += 1
		return { id = nextId, rank = rank, suit = ((nextId - 1) % 4) + 1 }
	end

	local function cards(ranks: { number }?): { Card }
		local out: { Card } = {}
		for i, rank in ipairs(ranks or {}) do
			out[i] = card(rank)
		end
		return out
	end

	-- false marks an already-used face-down slot
	local function downCards(ranks: { number | false }?): { Card | false }
		local out: { Card | false } = {}
		for i, rank in ipairs(ranks or {}) do
			out[i] = if rank then card(rank) else false
		end
		return out
	end

	-- Build a mid-game position by hand. Ranks: 11 J, 12 Q, 13 K, 14 A.
	local function position(spec: PositionSpec): GameState
		nextId = 100
		local state = Rules.newGame(#spec.players, makeRng(1), spec.config)
		for p, def in ipairs(spec.players) do
			local player = state.players[p]
			player.hand = cards(def.hand)
			player.ups = cards(def.ups)
			player.downs = downCards(def.downs)
			for slot = #player.downs + 1, 3 do
				player.downs[slot] = false
			end
			player.upsChosen = true
		end
		state.pile = cards(spec.pile)
		state.draw = cards(spec.draw)
		state.burned = {}
		state.phase = "play"
		state.turn = spec.turn or 1
		return state
	end

	local function ids(list: { Card }, ...: number): { number }
		local wanted = { ... }
		local out: { number } = {}
		local used: { [number]: boolean } = {}
		for _, rank in ipairs(wanted) do
			for _, card in ipairs(list) do
				if card.rank == rank and not used[card.id] then
					used[card.id] = true
					table.insert(out, card.id)
					break
				end
			end
		end
		expect(#out == #wanted, "test setup: card not found")
		return out
	end

	-- The first event of a type in what an action returned (nil if refused or absent).
	local function hasEvent(outcome: { GameEvent } | Types.Refusal, eventType: Types.EventType): GameEvent?
		if typeof(outcome) == "string" then
			return nil
		end
		for _, event in ipairs(outcome) do
			if event.type == eventType then
				return event
			end
		end
		return nil
	end

	local function mustHave(outcome: { GameEvent } | Types.Refusal, eventType: Types.EventType): GameEvent
		local event = hasEvent(outcome, eventType)
		assert(event, "expected a " .. eventType .. " event")
		return event
	end

	local full: SeatSpec = { hand = { 5, 9, 13 }, ups = { 14, 14, 2 }, downs = { 4, 4, 4 } }

	test("deal gives 3 downs and 6 hand cards to 2-5 players", function()
		for n = 2, 5 do
			local state = Rules.newGame(n, makeRng(n))
			for p = 1, n do
				expect(#state.players[p].downs == 3, "downs")
				expect(#state.players[p].hand == 6, "hand")
			end
			expect(#state.draw == 52 - 9 * n, "draw pile size")
		end
	end)

	test("1 or 6 players is refused", function()
		expect(not pcall(Rules.newGame, 1, makeRng(1)), "1 player")
		expect(not pcall(Rules.newGame, 6, makeRng(1)), "6 players")
	end)

	test("choosing ups needs exactly 3 of your own cards", function()
		local state = Rules.newGame(3, makeRng(7))
		local hand = state.players[1].hand
		expect(not Rules.chooseUps(state, 1, { hand[1].id, hand[2].id }), "two cards")
		expect(not Rules.chooseUps(state, 1, { hand[1].id, hand[1].id, hand[2].id }), "duplicate")
		expect(not Rules.chooseUps(state, 1, { hand[1].id, hand[2].id, state.players[2].hand[1].id }), "not yours")
		expect(Rules.chooseUps(state, 1, { hand[1].id, hand[2].id, hand[3].id }), "valid")
		expect(#state.players[1].hand == 3 and #state.players[1].ups == 3, "3 and 3")
		expect(not Rules.chooseUps(state, 1, Rules.suggestUps(state, 1)), "twice")
	end)

	test("lowest card opens and must be led", function()
		local state = Rules.newGame(4, makeRng(11))
		local ok, events = Rules.beginPlay(state)
		expect(ok, "beginPlay")
		local opener = state.turn
		local lowest = 99
		for p = 1, 4 do
			for _, card in ipairs(state.players[p].hand) do
				if card.rank ~= 2 and card.rank ~= 10 then
					lowest = math.min(lowest, card.rank)
				end
			end
		end
		expect(state.openingRank == lowest, "opening rank is the lowest non-special")
		expect(mustHave(events, "begin").player == opener, "begin event")
		for _, card in ipairs(state.players[opener].hand) do
			if card.rank ~= lowest then
				local okPlay, why = Rules.play(state, opener, { card.id })
				expect(not okPlay and why == "MustOpenWithLowest", "other cards refused")
				break
			end
		end
		expect(Rules.play(state, opener, ids(state.players[opener].hand, lowest)), "lowest accepted")
		expect(state.openingRank == nil, "restriction lifted")
	end)

	test("must play equal or higher", function()
		local state = position({ players = { full, full }, pile = { 9 } })
		local hand = state.players[1].hand
		local ok, why = Rules.play(state, 1, ids(hand, 5))
		expect(not ok and why == "TooLow", "5 on 9 refused")
		expect(Rules.play(state, 1, ids(hand, 9)), "9 on 9 allowed")
		expect(state.turn == 2, "turn passes")
	end)

	test("out of turn and foreign cards are refused", function()
		local state = position({ players = { full, full }, pile = { 3 } })
		local ok, why = Rules.play(state, 2, ids(state.players[2].hand, 5))
		expect(not ok and why == "NotYourTurn", "not your turn")
		ok, why = Rules.play(state, 1, ids(state.players[2].hand, 5))
		expect(not ok and why == "NotInHand", "not in hand")
		ok, why = Rules.play(state, 1, ids(state.players[1].hand, 5, 9))
		expect(not ok and why == "MustMatchRank", "mixed ranks")
	end)

	test("2 goes on anything and resets the pile", function()
		local state = position({
			players = { { hand = { 2, 5, 5 }, downs = { 4 } }, { hand = { 3, 8, 8 }, downs = { 4 } } },
			pile = { 14 },
		})
		expect(Rules.play(state, 1, ids(state.players[1].hand, 2)), "2 on ace")
		expect(Rules.play(state, 2, ids(state.players[2].hand, 3)), "3 on 2")
	end)

	test("7 forces 7 or lower; 2 and 10 still allowed", function()
		local spec = {
			players = { { hand = { 8, 6, 2, 10, 7 }, downs = { 4 } }, { hand = { 3, 8, 8 }, downs = { 4 } } },
			pile = { 7 },
		}
		local state = position(spec)
		local ok, why = Rules.play(state, 1, ids(state.players[1].hand, 8))
		expect(not ok and why == "SevenNeedsLower", "8 on 7 refused")
		expect(Rules.play(state, 1, ids(state.players[1].hand, 6)), "6 on 7")
		state = position(spec)
		expect(Rules.play(state, 1, ids(state.players[1].hand, 7)), "7 on 7")
		state = position(spec)
		expect(Rules.play(state, 1, ids(state.players[1].hand, 2)), "2 on 7")
		expect(Rules.play(state, 2, ids(state.players[2].hand, 8)), "2 cancels the 7")
		state = position(spec)
		expect(Rules.play(state, 1, ids(state.players[1].hand, 10)), "10 on 7")
	end)

	test("7 cannot go on a higher card", function()
		local state = position({ players = { { hand = { 7, 7, 7 }, downs = { 4 } }, full }, pile = { 9 } })
		expect(not Rules.play(state, 1, ids(state.players[1].hand, 7)), "7 on 9 refused")
	end)

	test("10 clears the pile and the same player goes again", function()
		local state = position({
			players = { { hand = { 10, 5, 5 }, downs = { 4 } }, full },
			pile = { 3, 9, 14 },
			draw = { 6, 6 },
		})
		local ok, events = Rules.play(state, 1, ids(state.players[1].hand, 10))
		expect(ok, "10 on ace")
		expect(#state.pile == 0 and #state.burned == 4, "pile burned")
		expect(mustHave(events, "burn").reason == "ten", "burn event")
		expect(state.turn == 1, "same player")
		expect(#state.players[1].hand == 3, "drew back to 3")
		expect(Rules.play(state, 1, ids(state.players[1].hand, 5, 5)), "plays again, anything")
		expect(state.turn == 2, "then turn passes")
	end)

	test("four of a kind built across turns clears the pile", function()
		local state = position({
			players = { { hand = { 8, 8, 12 }, downs = { 4 } }, { hand = { 8, 3, 3 }, downs = { 4 } } },
			pile = { 5, 8 },
		})
		expect(Rules.play(state, 1, ids(state.players[1].hand, 8, 8)), "two 8s")
		expect(#state.pile == 4, "no burn yet")
		local ok, events = Rules.play(state, 2, ids(state.players[2].hand, 8))
		expect(ok and mustHave(events, "burn").reason == "fourOfAKind", "fourth 8 burns")
		expect(#state.pile == 0 and state.turn == 2, "player 2 goes again")
	end)

	test("four of a kind played at once clears the pile", function()
		local state = position({ players = { { hand = { 6, 6, 6, 6, 9 }, downs = { 4 } }, full }, pile = { 4 } })
		local ok, events = Rules.play(state, 1, ids(state.players[1].hand, 6, 6, 6, 6))
		expect(ok and hasEvent(events, "burn"), "burn")
		expect(state.turn == 1, "goes again")
	end)

	test("three of a kind does not clear", function()
		local state = position({ players = { { hand = { 6, 6, 6, 9 }, downs = { 4 } }, full }, pile = { 4 } })
		Rules.play(state, 1, ids(state.players[1].hand, 6, 6, 6))
		expect(#state.pile == 4 and state.turn == 2, "no burn")
	end)

	test("picking up: pile joins hand; turn passes; allowed by choice", function()
		local state = position({ players = { { hand = { 3, 4, 5 }, downs = { 4 } }, full }, pile = { 9, 13 } })
		expect(Rules.canPickUp(state, 1), "stuck player can pick up")
		local ok = Rules.pickUp(state, 1)
		expect(ok and #state.players[1].hand == 5 and #state.pile == 0, "took the pile")
		expect(state.turn == 2, "turn passes")
		state = position({ players = { { hand = { 3, 4, 14 }, downs = { 4 } }, full }, pile = { 9, 13 } })
		expect(Rules.pickUp(state, 1), "may pick up by choice even with a playable ace")
		expect(#state.players[1].hand == 5 and state.turn == 2, "took the pile, turn passes")
		state = position({ players = { { hand = { 3, 4, 14 }, downs = { 4 } }, full }, pile = {} })
		expect(not Rules.pickUp(state, 1), "nothing to pick up from an empty pile")
		state = position({ players = { { downs = { 4, 4, 4 } }, full }, pile = { 9 } })
		expect(not Rules.pickUp(state, 1), "down-card stage must flip, not pick up")
	end)

	test("choice pick-up can be switched off as a house rule", function()
		local state = position({
			players = { { hand = { 3, 4, 14 }, downs = { 4 } }, full },
			pile = { 9, 13 },
			config = { voluntaryPickup = false },
		})
		local ok, why = Rules.pickUp(state, 1)
		expect(not ok and why == "YouCanPlay", "refused when able to play")
	end)

	test("a 7 only restricts the very next card", function()
		local state = position({
			players = { { hand = { 6, 5, 5 }, downs = { 4 } }, { hand = { 13, 8, 8 }, downs = { 4 } } },
			pile = { 7 },
		})
		expect(Rules.play(state, 1, ids(state.players[1].hand, 6)), "6 on 7")
		expect(Rules.play(state, 2, ids(state.players[2].hand, 13)), "king on the 6: restriction is gone")
	end)

	test("draw back up to 3, never above", function()
		local state = position({
			players = { { hand = { 5, 5, 9 }, downs = { 4 } }, full },
			pile = { 3 },
			draw = { 11, 12, 13, 14 },
		})
		Rules.play(state, 1, ids(state.players[1].hand, 5, 5))
		expect(#state.players[1].hand == 3 and #state.draw == 2, "drew two")
		state = position({
			players = { { hand = { 5, 6, 9, 9, 12 }, downs = { 4 } }, full },
			pile = { 3 },
			draw = { 11, 12 },
		})
		Rules.play(state, 1, ids(state.players[1].hand, 5))
		expect(#state.players[1].hand == 4 and #state.draw == 2, "no draw above 3")
	end)

	test("ups become the hand when hand and draw pile are empty", function()
		local state = position({
			players = { { hand = { 9 }, ups = { 14, 13, 2 }, downs = { 4, 4, 4 } }, full },
			pile = { 3 },
		})
		local ok, events = Rules.play(state, 1, ids(state.players[1].hand, 9))
		expect(ok and hasEvent(events, "takeUps"), "takeUps event")
		expect(#state.players[1].hand == 3 and #state.players[1].ups == 0, "ups in hand")
	end)

	test("ups stay on the table while the draw pile lasts", function()
		local state = position({
			players = { { hand = { 9 }, ups = { 14, 13, 2 }, downs = { 4, 4, 4 } }, full },
			pile = { 3 },
			draw = { 6 },
		})
		Rules.play(state, 1, ids(state.players[1].hand, 9))
		expect(#state.players[1].ups == 3 and #state.players[1].hand == 1, "drew instead")
	end)

	test("down cards: cannot flip while holding cards", function()
		local state = position({ players = { full, full }, pile = { 3 } })
		local ok, why = Rules.flipDown(state, 1, 1)
		expect(not ok and why == "PlayYourHandFirst", "refused")
	end)

	test("down cards: a legal flip is played", function()
		local state = position({ players = { { downs = { 12, 4, 4 } }, full }, pile = { 9 } })
		local ok, events = Rules.flipDown(state, 1, 1)
		expect(ok and mustHave(events, "play").from == "down", "played from down")
		local top = Rules.topCard(state)
		expect(top and top.rank == 12 and state.turn == 2, "on the pile")
		expect(state.players[1].downs[1] == false, "slot emptied")
		expect(not Rules.flipDown(state, 2, 1), "p2 still has a hand")
	end)

	test("down cards: an illegal flip picks up the pile plus the card", function()
		local state = position({ players = { { downs = { 4, 12, 12 } }, full }, pile = { 9, 13 } })
		local ok, events = Rules.flipDown(state, 1, 1)
		expect(ok and hasEvent(events, "flipFail") and hasEvent(events, "pickup"), "events")
		expect(#state.players[1].hand == 3 and #state.pile == 0 and state.turn == 2, "picked up 3 cards")
		expect(Rules.stage(state, 1) == "hand", "must play hand before next down")
	end)

	test("last card wins at once, even a 10", function()
		local state =
			position({ players = { { downs = { false, false, 10 } :: { number | false } }, full }, pile = { 14 } })
		local ok, events = Rules.flipDown(state, 1, 3)
		expect(ok and mustHave(events, "win").player == 1, "win event")
		expect(state.phase == "over" and state.winner == 1, "game over")
		expect(not Rules.play(state, 2, ids(state.players[2].hand, 5)), "no moves after the win")
	end)

	test("the game ending turns up every face-down card left on the table", function()
		local state = position({
			players = {
				{ downs = { false, false, 10 } :: { number | false } },
				{ hand = { 5 }, downs = { 4, false, 9 } :: { number | false } },
			},
			pile = { 14 },
		})
		local before = Rules.viewFor(state, 1).players[2]
		expect(before.revealed == nil, "nothing is shown while the game is on")
		local ok, events = Rules.flipDown(state, 1, 3)
		expect(ok, "the winning flip")
		local shown: { [number]: number } = {}
		for _, event in ipairs(if typeof(events) == "table" then events else {}) do
			if event.type == "reveal" then
				expect(event.player == 2 and event.card ~= nil and event.slot ~= nil, "whose card and where")
				shown[event.slot or 0] = if event.card then event.card.rank else 0
			end
		end
		expect(shown[1] == 4 and shown[2] == nil and shown[3] == 9, "the two cards left, in their slots")
		for viewer = 1, 2 do
			local revealed = Rules.viewFor(state, viewer).players[2].revealed
			expect(revealed ~= nil, "the view of a finished game shows them")
			local first, second = (revealed :: { Card | false })[1], (revealed :: { Card | false })[2]
			expect(typeof(first) == "table" and first.rank == 4 and second == false, "as cards, with gaps")
		end
	end)

	test("views hide other hands, all downs and the draw pile", function()
		local state = Rules.newGame(3, makeRng(5))
		Rules.beginPlay(state)
		local view = Rules.viewFor(state, 2)
		expect(view.players[2].hand ~= nil, "own hand present")
		expect(view.players[1].hand == nil and view.players[3].hand == nil, "other hands hidden")
		for p = 1, 3 do
			for _, down in ipairs(view.players[p].downs) do
				expect(type(down) == "boolean", "downs are only true/false")
			end
		end
		expect((view :: any).draw == nil and type(view.drawCount) == "number", "draw pile is only a count")
		local redacted = Rules.redactEvent({ type = "draw", player = 1, cards = { { id = 1, rank = 5, suit = 1 } } }, 2)
		expect(redacted.cards == nil and redacted.count == 1, "draw faces hidden from others")
	end)

	local games, totalTurns, maxTurns = 0, 0, 0
	-- The order a fresh deal leaves the 52 cards in: each seat's face-down cards and
	-- hand, then the draw pile.
	local function dealtOrder(state: GameState): { Card }
		local order: { Card } = {}
		for _, player in ipairs(state.players) do
			for _, down in ipairs(player.downs) do
				if typeof(down) == "table" then
					table.insert(order, down)
				end
			end
			table.move(player.hand, 1, #player.hand, #order + 1, order)
		end
		table.move(state.draw, 1, #state.draw, #order + 1, order)
		return order
	end

	test("every deal is one standard deck: 52 cards, 13 ranks in 4 suits, no repeats", function()
		for seed = 1, 200 do
			local order = dealtOrder(Rules.newGame(2 + seed % 4, makeRng(seed)))
			expect(#order == 52, "dealt " .. #order .. " cards")
			local seen: { [number]: boolean } = {}
			for _, dealt in ipairs(order) do
				local key = dealt.rank * 10 + dealt.suit
				expect(dealt.rank >= 2 and dealt.rank <= 14 and dealt.suit >= 1 and dealt.suit <= 4, "not a real card")
				expect(not seen[key], "the same card was dealt twice")
				seen[key] = true
			end
		end
	end)

	test("the shuffle has no bias: every card is equally likely to land anywhere", function()
		-- Count where each card lands over many shuffles and compare with an even
		-- spread (a chi-squared test over all 52 x 52 card-and-place pairs).
		local SHUFFLES = 10400
		local rng = makeRng(20261130)
		local landed: { { number } } = table.create(52)
		for id = 1, 52 do
			landed[id] = table.create(52, 0)
		end
		for _ = 1, SHUFFLES do
			for place, dealt in ipairs(dealtOrder(Rules.newGame(4, rng))) do
				landed[dealt.id][place] += 1
			end
		end
		local expected = SHUFFLES / 52
		local chi = 0
		for id = 1, 52 do
			for place = 1, 52 do
				local off = landed[id][place] - expected
				chi += off * off / expected
			end
		end
		-- a fair shuffle scores about 2601 here, give or take 72; a biased one scores far higher
		expect(chi < 2601 + 5 * 72, "shuffle looks biased: chi-squared " .. math.floor(chi))
		expect(chi > 2601 - 5 * 72, "shuffle looks too even to be random: chi-squared " .. math.floor(chi))
	end)

	test("no two games get the same deck", function()
		-- the server makes its random source exactly like this, once per game
		local function freshRng(): Types.Rng
			local random = Random.new()
			return function(n: number): number
				return random:NextInteger(1, n)
			end
		end
		local seen: { [string]: boolean } = {}
		for _ = 1, 300 do
			local ids: { string } = {}
			for i, dealt in ipairs(dealtOrder(Rules.newGame(4, freshRng()))) do
				ids[i] = tostring(dealt.id)
			end
			local deck = table.concat(ids, ",")
			expect(not seen[deck], "two games were dealt the same deck")
			seen[deck] = true
		end
	end)

	test("a seat nobody plays is dealt nothing and never gets a turn", function()
		-- four seats, friends in 1 and 3 only
		local absent = { [2] = true, [4] = true }
		local state = Rules.newGame(4, makeRng(21), nil, nil, absent)
		for p = 1, 4 do
			local seat = state.players[p]
			local cards = #seat.hand + #seat.downs + #seat.ups
			expect(cards == (if absent[p] then 0 else 9), "seat " .. p .. " holds " .. cards)
		end
		expect(#state.draw == 52 - 18, "draw pile size")
		expect(Rules.allUpsChosen(state) == false, "the two present still choose")
		expect(Rules.beginPlay(state), "beginPlay")
		expect(not absent[state.turn], "an empty seat opened")
	end)

	test("fewer than 2 present players is refused", function()
		expect(not pcall(Rules.newGame, 4, makeRng(1), nil, nil, { [2] = true, [3] = true, [4] = true }), "1 present")
		expect(pcall(Rules.newGame, 4, makeRng(1), nil, nil, { [2] = true }), "3 present")
	end)

	test("300 friends-only games pass empty seats by and are won by someone present", function()
		for seed = 1, 300 do
			local rng = makeRng(seed + 4000)
			-- 2 or 3 of the four seats are played; which ones varies with the seed
			local absent: { [number]: boolean } = { [seed % 4 + 1] = true }
			if seed % 2 == 0 then
				absent[(seed + 1) % 4 + 1] = true
			end
			local state = Rules.newGame(4, rng, nil, nil, absent)
			expect(Rules.beginPlay(state), "beginPlay")
			local turns = 0
			while state.phase == "play" do
				turns += 1
				expect(turns < 20000, "game did not finish (seed " .. seed .. ")")
				local p = state.turn
				expect(not absent[p], "an empty seat was given a turn (seed " .. seed .. ")")
				local ok, why = Bot.apply(state, p, Bot.chooseMove(state, p, rng))
				expect(ok, "bot made an illegal move: " .. tostring(why))
			end
			local winner = state.winner
			expect(winner ~= nil and not absent[winner], "an empty seat won")
		end
	end)

	test("600 bot games finish with all 52 cards accounted for", function()
		for n = 2, 5 do
			for seed = 1, 150 do
				local rng = makeRng(seed * 10 + n)
				local state = Rules.newGame(n, rng)
				expect(Rules.beginPlay(state), "beginPlay")
				local turns = 0
				while state.phase == "play" do
					turns += 1
					expect(turns < 20000, "game did not finish (seed " .. seed .. ", " .. n .. " players)")
					local p = state.turn
					local move = Bot.chooseMove(state, p, rng)
					local ok, why = Bot.apply(state, p, move)
					expect(ok, "bot made an illegal move: " .. tostring(why))

					if turns % 25 == 0 or (state.phase :: Types.Phase) == "over" then
						local seen: { [number]: boolean }, count = {}, 0
						local function tally(list: { Card | false })
							for _, card in ipairs(list) do
								if typeof(card) == "table" then
									expect(not seen[card.id], "duplicate card")
									seen[card.id] = true
									count += 1
								end
							end
						end
						tally(state.draw)
						tally(state.pile)
						tally(state.burned)
						for _, player in ipairs(state.players) do
							tally(player.hand)
							tally(player.ups)
							tally(player.downs)
						end
						expect(count == 52, "card count is " .. count)
					end
				end
				local winner = state.winner
				expect(winner and Rules.stage(state, winner) == "done", "winner has no cards")
				games += 1
				totalTurns += turns
				maxTurns = math.max(maxTurns, turns)
			end
			task.wait()
		end
	end)
	report.stats = { games = games, averageTurns = games > 0 and totalTurns / games or 0, maxTurns = maxTurns }

	return report
end
