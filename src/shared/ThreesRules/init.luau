--!strict
--[[
	ThreesRules — the complete rules of Threes as a pure module.

	No Roblox APIs are used here, so the same code runs on the server (the
	authority), on the client (to highlight legal cards), in bots, in the
	tutorial and in tests.

	Card:   { id = 1..52, rank = 2..14, suit = 1..4 }   (11 J, 12 Q, 13 K, 14 A)
	Every mutating function returns  ok, eventsOrError.
	Events are plain tables ({ type = "play", ... }) the client animates in order.

	This module is the one door: it holds the turn (play, flip, pick up) and hands on
	the rest from its children — Setup (deal, saved cards, who opens), Legal (what may
	be played), View (what each player may see), Cards (list helpers).

	House rules live in Setup.DEFAULT_CONFIG, Legal.canPlayRank and shouldBurn below.
]]

local Types = require(script.Parent.Types)
local Cards = require(script.Cards)
local Legal = require(script.Legal)
local Setup = require(script.Setup)
local View = require(script.View)

type Card = Types.Card
type GameState = Types.GameState
type GameEvent = Types.GameEvent
type BurnReason = Types.BurnReason
type Refusal = Types.Refusal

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

Rules.MIN_PLAYERS = Setup.MIN_PLAYERS
Rules.MAX_PLAYERS = Setup.MAX_PLAYERS
Rules.DEFAULT_CONFIG = Setup.DEFAULT_CONFIG

-- before the first card
Rules.strength = Setup.strength
Rules.newGame = Setup.newGame
Rules.chooseUps = Setup.chooseUps
Rules.suggestUps = Setup.suggestUps
Rules.allUpsChosen = Setup.allUpsChosen
Rules.beginPlay = Setup.beginPlay

-- what is legal
Rules.topCard = Legal.topCard
Rules.canPlayRank = Legal.canPlayRank
Rules.stage = Legal.stage
Rules.legalRanks = Legal.legalRanks
Rules.hasLegalPlay = Legal.hasLegalPlay
Rules.canPickUp = Legal.canPickUp
Rules.whyNot = Legal.whyNot

-- what each player may see
Rules.viewFor = View.viewFor
Rules.redactEvent = View.redactEvent

local function refuse(reason: Refusal): (boolean, Outcome)
	return false, reason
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

-- The next seat round the table that somebody is playing.
local function nextSeat(state: GameState, p: number): number
	local n = #state.players
	local seat = p
	for _ = 1, n do
		seat = (seat % n) + 1
		if not state.absent[seat] then
			return seat
		end
	end
	return p
end

-- Runs after cards land on the pile: burn, refill, pick up ups, win, next turn.
-- The game is over: every face-down card still on the table is turned up, seat by seat,
-- so nobody is left wondering what they were sitting on. The cards stay where they are in
-- the state; these events only say what to show.
local function revealDowns(state: GameState, events: { GameEvent })
	for q, player in ipairs(state.players) do
		for slot, card in ipairs(player.downs) do
			if typeof(card) == "table" then
				table.insert(events, { type = "reveal", player = q, card = card, slot = slot })
			end
		end
	end
end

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
		local card = Cards.take(state.draw)
		table.insert(player.hand, card)
		table.insert(drawn, card)
	end
	if #drawn > 0 then
		table.insert(events, { type = "draw", player = p, cards = drawn })
	end

	if #player.hand == 0 and #state.draw == 0 and #player.ups > 0 then
		player.hand = player.ups
		player.ups = {}
		table.insert(events, { type = "takeUps", player = p, cards = Cards.copyCards(player.hand) })
	end

	if Rules.stage(state, p) == "done" then
		state.phase = "over"
		state.winner = p
		table.insert(events, { type = "win", player = p })
		revealDowns(state, events)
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
		local index = Cards.indexOfId(player.hand, cardId)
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
		local card = Cards.take(player.hand, Cards.indexOfId(player.hand, cardId))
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

Rules._downsLeft = Cards.downsLeft

return Rules
