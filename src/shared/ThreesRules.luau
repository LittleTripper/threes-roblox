--!nonstrict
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

local Rules = {}

Rules.RANK_NAMES = {
	[2] = "2", [3] = "3", [4] = "4", [5] = "5", [6] = "6", [7] = "7", [8] = "8",
	[9] = "9", [10] = "10", [11] = "J", [12] = "Q", [13] = "K", [14] = "A",
}
Rules.SUIT_NAMES = { "Spades", "Hearts", "Diamonds", "Clubs" }

Rules.MIN_PLAYERS = 2
Rules.MAX_PLAYERS = 5

Rules.DEFAULT_CONFIG = {
	handSize = 3, -- cards you draw back up to while the draw pile lasts
	upCount = 3,
	downCount = 3,
	resetRank = 2, -- playable on anything; next player may play anything
	lowRank = 7, -- next card must be this rank or lower
	burnRank = 10, -- playable on anything; clears the pile; play again
	fourOfAKindBurns = true,
	voluntaryPickup = true, -- a player may pick up the pile even when they could play
}

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------

local function indexOfId(list, id)
	for i, card in ipairs(list) do
		if card.id == id then
			return i
		end
	end
	return nil
end

local function downsLeft(player)
	local n = 0
	for _, card in ipairs(player.downs) do
		if card then
			n += 1
		end
	end
	return n
end

local function copyCards(list)
	local out = table.create(#list)
	for i, card in ipairs(list) do
		out[i] = card
	end
	return out
end

-- Higher = better card to keep. Used for auto-choosing ups and by bots.
function Rules.strength(config, rank)
	if rank == config.burnRank then
		return 16
	elseif rank == config.resetRank then
		return 15
	end
	return rank
end

-- Value used only to decide who opens: specials never count as "lowest".
local function openingValue(config, rank)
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
function Rules.newGame(numPlayers, rng, configOverrides, deckOrder)
	assert(
		numPlayers >= Rules.MIN_PLAYERS and numPlayers <= Rules.MAX_PLAYERS,
		"Threes needs 2 to 5 players"
	)
	local config = table.clone(Rules.DEFAULT_CONFIG)
	if configOverrides then
		for key, value in pairs(configOverrides) do
			config[key] = value
		end
	end

	local deck = table.create(52)
	local id = 0
	for suit = 1, 4 do
		for rank = 2, 14 do
			id += 1
			deck[id] = { id = id, rank = rank, suit = suit }
		end
	end
	if deckOrder then
		local byKey = {}
		for _, card in ipairs(deck) do
			byKey[card.rank * 10 + card.suit] = card
		end
		local ordered = {}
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

	local players = table.create(numPlayers)
	for p = 1, numPlayers do
		players[p] = { hand = {}, ups = {}, downs = {}, upsChosen = false }
	end
	for _ = 1, config.downCount do
		for p = 1, numPlayers do
			table.insert(players[p].downs, table.remove(deck))
		end
	end
	for _ = 1, config.upCount + config.handSize do
		for p = 1, numPlayers do
			table.insert(players[p].hand, table.remove(deck))
		end
	end

	return {
		config = config,
		rng = rng,
		players = players,
		draw = deck,
		pile = {},
		burned = {},
		phase = "setup", -- "setup" | "play" | "over"
		turn = 0,
		turnCount = 0,
		openingRank = nil, -- set for the very first play only
		winner = nil,
	}
end

-- Setup: choose which 3 of your 6 cards become face-up "ups".
function Rules.chooseUps(state, p, cardIds)
	if state.phase ~= "setup" then
		return false, "NotSetupPhase"
	end
	local player = state.players[p]
	if not player then
		return false, "NoSuchPlayer"
	end
	if player.upsChosen then
		return false, "AlreadyChosen"
	end
	if type(cardIds) ~= "table" or #cardIds ~= state.config.upCount then
		return false, "ChooseExactlyThree"
	end
	local seen = {}
	for _, cardId in ipairs(cardIds) do
		if type(cardId) ~= "number" or seen[cardId] or not indexOfId(player.hand, cardId) then
			return false, "InvalidCard"
		end
		seen[cardId] = true
	end
	for _, cardId in ipairs(cardIds) do
		table.insert(player.ups, table.remove(player.hand, indexOfId(player.hand, cardId)))
	end
	player.upsChosen = true
	return true, { { type = "upsChosen", player = p } }
end

-- The three strongest cards (used when the setup timer runs out, and by bots).
function Rules.suggestUps(state, p)
	local config = state.config
	local sorted = copyCards(state.players[p].hand)
	table.sort(sorted, function(a, b)
		local sa, sb = Rules.strength(config, a.rank), Rules.strength(config, b.rank)
		if sa ~= sb then
			return sa > sb
		end
		return a.id < b.id
	end)
	local ids = {}
	for i = 1, config.upCount do
		ids[i] = sorted[i].id
	end
	return ids
end

function Rules.allUpsChosen(state)
	for _, player in ipairs(state.players) do
		if not player.upsChosen then
			return false
		end
	end
	return true
end

-- Ends setup. The player with the lowest hand card opens and must lead with it.
function Rules.beginPlay(state)
	if state.phase ~= "setup" then
		return false, "NotSetupPhase"
	end
	for p in ipairs(state.players) do
		if not state.players[p].upsChosen then
			Rules.chooseUps(state, p, Rules.suggestUps(state, p))
		end
	end

	local n = #state.players
	local firstSeat = state.rng(n) -- ties go clockwise from a random seat
	local bestPlayer, bestValue, bestRank
	for offset = 0, n - 1 do
		local p = ((firstSeat - 1 + offset) % n) + 1
		for _, card in ipairs(state.players[p].hand) do
			local value = openingValue(state.config, card.rank)
			if bestValue == nil or value < bestValue then
				bestPlayer, bestValue, bestRank = p, value, card.rank
			end
		end
	end

	state.phase = "play"
	state.turn = bestPlayer
	state.openingRank = bestRank
	return true, {
		{ type = "begin", player = bestPlayer, openingRank = bestRank },
		{ type = "turn", player = bestPlayer },
	}
end

----------------------------------------------------------------------
-- what is legal
----------------------------------------------------------------------

function Rules.topCard(state)
	return state.pile[#state.pile]
end

-- Can a card of this rank go on the pile right now?
function Rules.canPlayRank(state, rank)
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
function Rules.stage(state, p)
	local player = state.players[p]
	if #player.hand > 0 then
		return "hand"
	elseif downsLeft(player) > 0 then
		return "down"
	end
	return "done"
end

-- { [rank] = { cards in hand of that rank } } for every rank that is legal now.
function Rules.legalRanks(state, p)
	local out = {}
	for _, card in ipairs(state.players[p].hand) do
		if Rules.canPlayRank(state, card.rank) then
			out[card.rank] = out[card.rank] or {}
			table.insert(out[card.rank], card)
		end
	end
	return out
end

function Rules.hasLegalPlay(state, p)
	return next(Rules.legalRanks(state, p)) ~= nil
end

function Rules.canPickUp(state, p)
	if state.phase ~= "play" or state.turn ~= p then
		return false
	end
	if #state.pile == 0 or Rules.stage(state, p) ~= "hand" then
		return false
	end
	return state.config.voluntaryPickup or not Rules.hasLegalPlay(state, p)
end

-- Why a rank can't be played, as a key the UI turns into a friendly sentence.
function Rules.whyNot(state, rank)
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

local function shouldBurn(state)
	local pile = state.pile
	local n = #pile
	if n == 0 then
		return false
	end
	local rank = pile[n].rank
	if rank == state.config.burnRank then
		return true, "ten"
	end
	if
		state.config.fourOfAKindBurns
		and n >= 4
		and pile[n - 1].rank == rank
		and pile[n - 2].rank == rank
		and pile[n - 3].rank == rank
	then
		return true, "fourOfAKind"
	end
	return false
end

local function nextSeat(state, p)
	return (p % #state.players) + 1
end

-- Runs after cards land on the pile: burn, refill, pick up ups, win, next turn.
local function afterPlacement(state, p, events)
	local config = state.config
	local player = state.players[p]
	state.openingRank = nil
	state.turnCount += 1

	local again = false
	local burn, reason = shouldBurn(state)
	if burn then
		local count = #state.pile
		for _, card in ipairs(state.pile) do
			table.insert(state.burned, card)
		end
		state.pile = {}
		again = true
		table.insert(events, { type = "burn", player = p, reason = reason, count = count })
	end

	local drawn = {}
	while #player.hand < config.handSize and #state.draw > 0 do
		local card = table.remove(state.draw)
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

local function takePile(state, p, events, extraCard)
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
function Rules.play(state, p, cardIds)
	if state.phase ~= "play" then
		return false, "NotPlaying"
	end
	if state.turn ~= p then
		return false, "NotYourTurn"
	end
	if type(cardIds) ~= "table" or #cardIds < 1 or #cardIds > 4 then
		return false, "InvalidCards"
	end
	local player = state.players[p]
	local rank
	local seen = {}
	for _, cardId in ipairs(cardIds) do
		if type(cardId) ~= "number" or seen[cardId] then
			return false, "InvalidCards"
		end
		seen[cardId] = true
		local index = indexOfId(player.hand, cardId)
		if not index then
			return false, "NotInHand"
		end
		local card = player.hand[index]
		if rank and card.rank ~= rank then
			return false, "MustMatchRank"
		end
		rank = card.rank
	end
	if not Rules.canPlayRank(state, rank) then
		return false, Rules.whyNot(state, rank)
	end

	local played = {}
	for _, cardId in ipairs(cardIds) do
		local card = table.remove(player.hand, indexOfId(player.hand, cardId))
		table.insert(state.pile, card)
		table.insert(played, card)
	end
	local events = { { type = "play", player = p, cards = played, from = "hand" } }
	afterPlacement(state, p, events)
	return true, events
end

-- Flip one of your face-down cards (only when hand and ups are gone).
function Rules.flipDown(state, p, slot)
	if state.phase ~= "play" then
		return false, "NotPlaying"
	end
	if state.turn ~= p then
		return false, "NotYourTurn"
	end
	if Rules.stage(state, p) ~= "down" then
		return false, "PlayYourHandFirst"
	end
	local player = state.players[p]
	local card = type(slot) == "number" and player.downs[slot]
	if not card then
		return false, "NoCardThere"
	end
	player.downs[slot] = false

	local events = {}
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
function Rules.pickUp(state, p)
	if state.phase ~= "play" then
		return false, "NotPlaying"
	end
	if state.turn ~= p then
		return false, "NotYourTurn"
	end
	if not Rules.canPickUp(state, p) then
		return false, "YouCanPlay"
	end
	local events = {}
	takePile(state, p, events, nil)
	return true, events
end

----------------------------------------------------------------------
-- what each player is allowed to see
----------------------------------------------------------------------

-- A copy of the game safe to send to player `viewer` (nil = spectator).
-- Never contains other players' hands, anyone's downs, or the draw pile.
function Rules.viewFor(state, viewer)
	local view = {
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
		local downs = {}
		for slot, card in ipairs(player.downs) do
			downs[slot] = card and true or false
		end
		local entry = {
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
		local legal = {}
		for rank in pairs(Rules.legalRanks(state, viewer)) do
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
function Rules.redactEvent(event, viewer)
	if event.type == "draw" and event.player ~= viewer then
		return { type = "draw", player = event.player, count = #event.cards }
	end
	return event
end

Rules._downsLeft = downsLeft

return Rules
