--!strict
--[[
	ThreesRules — the complete rules of Threes as a pure module.

	No Roblox APIs are used here, so the same code runs on the server (the
	authority), on the client (to highlight legal cards), in bots, in the
	tutorial and in tests.

	Card:   { id = 1..52, rank = 2..14, suit = 1..4 }   (11 J, 12 Q, 13 K, 14 A)
	Every mutating function returns  ok, eventsOrError.
	Events are plain tables ({ type = "play", ... }) the client animates in order.

	House rules live in DEFAULT_CONFIG and in canPlayRank / shouldBurn.
]]

local Types = require(script.Parent.Types)

type Card = Types.Card
type Config = Types.Config
type GameState = Types.GameState
type PlayerState = Types.PlayerState
type GameEvent = Types.GameEvent
type BurnReason = Types.BurnReason
type Refusal = Types.Refusal
type Stage = Types.Stage
type View = Types.View
type PlayerView = Types.PlayerView

-- What an action returns after `ok`: its events, or why it was refused.
type Outcome = { GameEvent } | Refusal

local Rules = {}

Rules.RANK_NAMES = {
	[2] = "2",
	[3] = "3",
	[4] = "4",
	[5] = "5",
	[6] = "6",
	[7] = "7",
	[8] = "8",
	[9] = "9",
	[10] = "10",
	[11] = "J",
	[12] = "Q",
	[13] = "K",
	[14] = "A",
} :: { [number]: string }
Rules.SUIT_NAMES = { "Spades", "Hearts", "Diamonds", "Clubs" }

Rules.MIN_PLAYERS = 2
Rules.MAX_PLAYERS = 5

local DEFAULT_CONFIG: Config = {
	handSize = 3, -- cards you draw back up to while the draw pile lasts
	upCount = 3,
	downCount = 3,
	resetRank = 2, -- playable on anything; next player may play anything
	lowRank = 7, -- next card must be this rank or lower
	burnRank = 10, -- playable on anything; clears the pile; play again
	fourOfAKindBurns = true,
	voluntaryPickup = true, -- a player may pick up the pile even when they could play
}
Rules.DEFAULT_CONFIG = DEFAULT_CONFIG

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------

local function refuse(reason: Refusal): (boolean, Outcome)
	return false, reason
end

local function indexOfId(list: { Card }, id: number): number?
	for i, card in ipairs(list) do
		if card.id == id then
			return i
		end
	end
	return nil
end

-- Removes and returns the card at `index` (the last card when nil). Errors if there is none.
local function take(list: { Card }, index: number?): Card
	local card = if index then table.remove(list, index) else table.remove(list)
	assert(card, "no card to take")
	return card
end

local function downsLeft(player: PlayerState): number
	local n = 0
	for _, card in ipairs(player.downs) do
		if card then
			n += 1
		end
	end
	return n
end

local function copyCards(list: { Card }): { Card }
	local out: { Card } = table.create(#list)
	for i, card in ipairs(list) do
		out[i] = card
	end
	return out
end

-- Higher = better card to keep. Used for auto-choosing ups and by bots.
function Rules.strength(config: Config, rank: number): number
	if rank == config.burnRank then
		return 16
	elseif rank == config.resetRank then
		return 15
	end
	return rank
end

-- Value used only to decide who opens: specials never count as "lowest".
local function openingValue(config: Config, rank: number): number
	if rank == config.resetRank or rank == config.burnRank then
		return rank + 100
	end
	return rank
end

----------------------------------------------------------------------
-- setup
----------------------------------------------------------------------

-- rng(n) must return an integer in 1..n
-- deckOrder (optional): a list of 52 {rank, suit} pairs to deal from the END of
-- (used by the tutorial to stack the deck).
function Rules.newGame(
	numPlayers: number,
	rng: Types.Rng,
	configOverrides: { [string]: any }?,
	deckOrder: { { number } }?
): GameState
	assert(numPlayers >= Rules.MIN_PLAYERS and numPlayers <= Rules.MAX_PLAYERS, "Threes needs 2 to 5 players")
	local config: Config = table.clone(DEFAULT_CONFIG)
	if configOverrides then
		for key, value in configOverrides do
			assert((config :: any)[key] ~= nil, "unknown config key " .. key);
			(config :: any)[key] = value
		end
	end

	local deck: { Card } = table.create(52)
	local id = 0
	for suit = 1, 4 do
		for rank = 2, 14 do
			id += 1
			deck[id] = { id = id, rank = rank, suit = suit }
		end
	end
	if deckOrder then
		local byKey: { [number]: Card } = {}
		for _, card in ipairs(deck) do
			byKey[card.rank * 10 + card.suit] = card
		end
		local ordered: { Card } = {}
		for i, pair in ipairs(deckOrder) do
			ordered[i] = byKey[pair[1] * 10 + pair[2]]
		end
		assert(#ordered == 52, "deckOrder must list all 52 cards")
		deck = ordered
	else
		for i = #deck, 2, -1 do
			local j = rng(i)
			deck[i], deck[j] = deck[j], deck[i]
		end
	end

	local players: { PlayerState } = table.create(numPlayers)
	for p = 1, numPlayers do
		players[p] = { hand = {}, ups = {}, downs = {}, upsChosen = false }
	end
	for _ = 1, config.downCount do
		for p = 1, numPlayers do
			table.insert(players[p].downs, take(deck))
		end
	end
	for _ = 1, config.upCount + config.handSize do
		for p = 1, numPlayers do
			table.insert(players[p].hand, take(deck))
		end
	end

	local state: GameState = {
		config = config,
		rng = rng,
		players = players,
		draw = deck,
		pile = {},
		burned = {},
		phase = "setup",
		turn = 0,
		turnCount = 0,
		openingRank = nil,
		winner = nil,
	}
	return state
end

-- Setup: choose which 3 of your 6 cards become face-up "ups".
function Rules.chooseUps(state: GameState, p: number, cardIds: { number }): (boolean, Outcome)
	if state.phase ~= "setup" then
		return refuse("NotSetupPhase")
	end
	local player = state.players[p]
	if not player then
		return refuse("NoSuchPlayer")
	end
	if player.upsChosen then
		return refuse("AlreadyChosen")
	end
	if #cardIds ~= state.config.upCount then
		return refuse("ChooseExactlyThree")
	end
	local seen: { [number]: boolean } = {}
	for _, cardId in ipairs(cardIds) do
		if seen[cardId] or not indexOfId(player.hand, cardId) then
			return refuse("InvalidCard")
		end
		seen[cardId] = true
	end
	for _, cardId in ipairs(cardIds) do
		table.insert(player.ups, take(player.hand, indexOfId(player.hand, cardId)))
	end
	player.upsChosen = true
	local events: { GameEvent } = { { type = "upsChosen", player = p } }
	return true, events
end

-- The three strongest cards (used when the setup timer runs out, and by bots).
function Rules.suggestUps(state: GameState, p: number): { number }
	local config = state.config
	local sorted = copyCards(state.players[p].hand)
	table.sort(sorted, function(a: Card, b: Card): boolean
		local sa, sb = Rules.strength(config, a.rank), Rules.strength(config, b.rank)
		if sa ~= sb then
			return sa > sb
		end
		return a.id < b.id
	end)
	local ids: { number } = {}
	for i = 1, config.upCount do
		ids[i] = sorted[i].id
	end
	return ids
end

function Rules.allUpsChosen(state: GameState): boolean
	for _, player in ipairs(state.players) do
		if not player.upsChosen then
			return false
		end
	end
	return true
end

-- Ends setup. The player with the lowest hand card opens and must lead with it.
function Rules.beginPlay(state: GameState): (boolean, Outcome)
	if state.phase ~= "setup" then
		return refuse("NotSetupPhase")
	end
	for p in ipairs(state.players) do
		if not state.players[p].upsChosen then
			Rules.chooseUps(state, p, Rules.suggestUps(state, p))
		end
	end

	local n = #state.players
	local firstSeat = state.rng(n) -- ties go clockwise from a random seat
	local bestPlayer, bestValue, bestRank = firstSeat, math.huge, nil :: number?
	for offset = 0, n - 1 do
		local p = ((firstSeat - 1 + offset) % n) + 1
		for _, card in ipairs(state.players[p].hand) do
			local value = openingValue(state.config, card.rank)
			if value < bestValue then
				bestPlayer, bestValue, bestRank = p, value, card.rank
			end
		end
	end

	state.phase = "play"
	state.turn = bestPlayer
	state.openingRank = bestRank
	local events: { GameEvent } = {
		{ type = "begin", player = bestPlayer, openingRank = bestRank },
		{ type = "turn", player = bestPlayer },
	}
	return true, events
end

----------------------------------------------------------------------
-- what is legal
----------------------------------------------------------------------

function Rules.topCard(state: GameState): Card?
	return state.pile[#state.pile]
end

-- Can a card of this rank go on the pile right now?
function Rules.canPlayRank(state: GameState, rank: number): boolean
	local config = state.config
	if state.openingRank then
		return rank == state.openingRank
	end
	if rank == config.resetRank or rank == config.burnRank then
		return true
	end
	local top = Rules.topCard(state)
	if not top or top.rank == config.resetRank then
		return true
	end
	if top.rank == config.lowRank then
		return rank <= config.lowRank
	end
	return rank >= top.rank
end

-- "hand": play from hand.  "down": must flip a down card.  "done": no cards.
function Rules.stage(state: GameState, p: number): Stage
	local player = state.players[p]
	if #player.hand > 0 then
		return "hand"
	elseif downsLeft(player) > 0 then
		return "down"
	end
	return "done"
end

-- { [rank] = { cards in hand of that rank } } for every rank that is legal now.
function Rules.legalRanks(state: GameState, p: number): { [number]: { Card } }
	local out: { [number]: { Card } } = {}
	for _, card in ipairs(state.players[p].hand) do
		if Rules.canPlayRank(state, card.rank) then
			local sameRank = out[card.rank]
			if sameRank then
				table.insert(sameRank, card)
			else
				out[card.rank] = { card }
			end
		end
	end
	return out
end

function Rules.hasLegalPlay(state: GameState, p: number): boolean
	return next(Rules.legalRanks(state, p)) ~= nil
end

function Rules.canPickUp(state: GameState, p: number): boolean
	if state.phase ~= "play" or state.turn ~= p then
		return false
	end
	if #state.pile == 0 or Rules.stage(state, p) ~= "hand" then
		return false
	end
	return state.config.voluntaryPickup or not Rules.hasLegalPlay(state, p)
end

-- Why a rank can't be played, as a key the UI turns into a friendly sentence.
function Rules.whyNot(state: GameState, rank: number): Refusal?
	if Rules.canPlayRank(state, rank) then
		return nil
	end
	if state.openingRank then
		return "MustOpenWithLowest"
	end
	local top = Rules.topCard(state)
	if top and top.rank == state.config.lowRank then
		return "SevenNeedsLower"
	end
	return "TooLow"
end

----------------------------------------------------------------------
-- turns
----------------------------------------------------------------------

local function shouldBurn(state: GameState): BurnReason?
	local pile = state.pile
	local n = #pile
	if n == 0 then
		return nil
	end
	local rank = pile[n].rank
	if rank == state.config.burnRank then
		return "ten"
	end
	if
		state.config.fourOfAKindBurns
		and n >= 4
		and pile[n - 1].rank == rank
		and pile[n - 2].rank == rank
		and pile[n - 3].rank == rank
	then
		return "fourOfAKind"
	end
	return nil
end

local function nextSeat(state: GameState, p: number): number
	return (p % #state.players) + 1
end

-- Runs after cards land on the pile: burn, refill, pick up ups, win, next turn.
local function afterPlacement(state: GameState, p: number, events: { GameEvent })
	local config = state.config
	local player = state.players[p]
	state.openingRank = nil
	state.turnCount += 1

	local again = false
	local reason: BurnReason? = shouldBurn(state)
	if reason then
		local count = #state.pile
		for _, card in ipairs(state.pile) do
			table.insert(state.burned, card)
		end
		state.pile = {}
		again = true
		local burned: GameEvent = { type = "burn", player = p, reason = reason, count = count }
		table.insert(events, burned)
	end

	local drawn: { Card } = {}
	while #player.hand < config.handSize and #state.draw > 0 do
		local card = take(state.draw)
		table.insert(player.hand, card)
		table.insert(drawn, card)
	end
	if #drawn > 0 then
		table.insert(events, { type = "draw", player = p, cards = drawn })
	end

	if #player.hand == 0 and #state.draw == 0 and #player.ups > 0 then
		player.hand = player.ups
		player.ups = {}
		table.insert(events, { type = "takeUps", player = p, cards = copyCards(player.hand) })
	end

	if Rules.stage(state, p) == "done" then
		state.phase = "over"
		state.winner = p
		table.insert(events, { type = "win", player = p })
		return
	end

	if again then
		table.insert(events, { type = "turn", player = p, extra = true })
	else
		state.turn = nextSeat(state, p)
		table.insert(events, { type = "turn", player = state.turn })
	end
end

local function takePile(state: GameState, p: number, events: { GameEvent }, extraCard: Card?)
	local player = state.players[p]
	local taken = state.pile
	state.pile = {}
	if extraCard then
		table.insert(taken, extraCard)
	end
	for _, card in ipairs(taken) do
		table.insert(player.hand, card)
	end
	state.turnCount += 1
	table.insert(events, { type = "pickup", player = p, cards = taken })
	state.turn = nextSeat(state, p)
	table.insert(events, { type = "turn", player = state.turn })
end

-- Play one or more cards of the same rank from your hand.
function Rules.play(state: GameState, p: number, cardIds: { number }): (boolean, Outcome)
	if state.phase ~= "play" then
		return refuse("NotPlaying")
	end
	if state.turn ~= p then
		return refuse("NotYourTurn")
	end
	if #cardIds < 1 or #cardIds > 4 then
		return refuse("InvalidCards")
	end
	local player = state.players[p]
	local rank: number? = nil
	local seen: { [number]: boolean } = {}
	for _, cardId in ipairs(cardIds) do
		if seen[cardId] then
			return refuse("InvalidCards")
		end
		seen[cardId] = true
		local index = indexOfId(player.hand, cardId)
		if not index then
			return refuse("NotInHand")
		end
		local card = player.hand[index]
		if rank and card.rank ~= rank then
			return refuse("MustMatchRank")
		end
		rank = card.rank
	end
	assert(rank, "at least one card was checked")
	if not Rules.canPlayRank(state, rank) then
		return refuse(Rules.whyNot(state, rank) or "TooLow")
	end

	local played: { Card } = {}
	for _, cardId in ipairs(cardIds) do
		local card = take(player.hand, indexOfId(player.hand, cardId))
		table.insert(state.pile, card)
		table.insert(played, card)
	end
	local events: { GameEvent } = { { type = "play", player = p, cards = played, from = "hand" } }
	afterPlacement(state, p, events)
	return true, events
end

-- Flip one of your face-down cards (only when hand and ups are gone).
function Rules.flipDown(state: GameState, p: number, slot: number): (boolean, Outcome)
	if state.phase ~= "play" then
		return refuse("NotPlaying")
	end
	if state.turn ~= p then
		return refuse("NotYourTurn")
	end
	if Rules.stage(state, p) ~= "down" then
		return refuse("PlayYourHandFirst")
	end
	local player = state.players[p]
	local inSlot = player.downs[slot]
	if typeof(inSlot) ~= "table" then
		return refuse("NoCardThere")
	end
	local card: Card = inSlot
	player.downs[slot] = false

	local events: { GameEvent } = {}
	if Rules.canPlayRank(state, card.rank) then
		table.insert(state.pile, card)
		table.insert(events, { type = "play", player = p, cards = { card }, from = "down", slot = slot })
		afterPlacement(state, p, events)
	else
		table.insert(events, { type = "flipFail", player = p, card = card, slot = slot })
		takePile(state, p, events, card)
	end
	return true, events
end

-- Pick up the whole pile (when you have nothing you can play).
function Rules.pickUp(state: GameState, p: number): (boolean, Outcome)
	if state.phase ~= "play" then
		return refuse("NotPlaying")
	end
	if state.turn ~= p then
		return refuse("NotYourTurn")
	end
	if not Rules.canPickUp(state, p) then
		return refuse("YouCanPlay")
	end
	local events: { GameEvent } = {}
	takePile(state, p, events, nil)
	return true, events
end

----------------------------------------------------------------------
-- what each player is allowed to see
----------------------------------------------------------------------

-- A copy of the game safe to send to player `viewer` (nil = spectator).
-- Never contains other players' hands, anyone's downs, or the draw pile.
function Rules.viewFor(state: GameState, viewer: number?): View
	local view: View = {
		phase = state.phase,
		turn = state.turn,
		winner = state.winner,
		openingRank = state.openingRank,
		drawCount = #state.draw,
		burnedCount = #state.burned,
		pileCount = #state.pile,
		pileTop = {},
		pile = copyCards(state.pile),
		players = {},
		you = viewer,
	}
	for i = math.max(1, #state.pile - 3), #state.pile do
		table.insert(view.pileTop, state.pile[i])
	end
	local showUps = state.phase ~= "setup"
	for p, player in ipairs(state.players) do
		local downs: { boolean } = {}
		for slot, card in ipairs(player.downs) do
			downs[slot] = card ~= false
		end
		local entry: PlayerView = {
			handCount = #player.hand,
			ups = (showUps or p == viewer) and copyCards(player.ups) or {},
			upsChosen = player.upsChosen,
			downs = downs,
			stage = Rules.stage(state, p),
		}
		if p == viewer then
			entry.hand = copyCards(player.hand)
		end
		view.players[p] = entry
	end
	if viewer and state.phase == "play" and state.turn == viewer then
		local legal: { number } = {}
		for rank in Rules.legalRanks(state, viewer) do
			table.insert(legal, rank)
		end
		table.sort(legal)
		view.legalRanks = legal
		view.canPickUp = Rules.canPickUp(state, viewer)
		view.mustFlip = Rules.stage(state, viewer) == "down"
	end
	return view
end

-- Hide card faces a viewer shouldn't see in an event (drawn cards).
function Rules.redactEvent(event: GameEvent, viewer: number?): GameEvent
	if event.type == "draw" and event.player ~= viewer then
		local hidden: GameEvent =
			{ type = "draw", player = event.player, count = if event.cards then #event.cards else 0 }
		return hidden
	end
	return event
end

Rules._downsLeft = downsLeft

return Rules
