--!strict
--[[
	Setup — everything before the first card is played: the house rules' numbers, the
	shuffle and deal, choosing the three saved cards, and who opens. Pure, no Roblox APIs.
]]

local Types = require(script.Parent.Parent.Types)
local Cards = require(script.Parent.Cards)

type Card = Types.Card
type Config = Types.Config
type GameState = Types.GameState
type PlayerState = Types.PlayerState
type GameEvent = Types.GameEvent
type Refusal = Types.Refusal

-- What an action returns after `ok`: its events, or why it was refused.
type Outcome = { GameEvent } | Refusal

local Setup = {}

Setup.MIN_PLAYERS = 2
Setup.MAX_PLAYERS = 5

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
Setup.DEFAULT_CONFIG = DEFAULT_CONFIG

local function refuse(reason: Refusal): (boolean, Outcome)
	return false, reason
end

-- Higher = better card to keep. Used for auto-choosing ups and by bots.
function Setup.strength(config: Config, rank: number): number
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

-- rng(n) must return an integer in 1..n
-- deckOrder (optional): a list of 52 {rank, suit} pairs to deal from the END of
-- (used by the tutorial to stack the deck).
function Setup.newGame(
	numPlayers: number,
	rng: Types.Rng,
	configOverrides: { [string]: any }?,
	deckOrder: { { number } }?,
	absent: { [number]: boolean }?
): GameState
	assert(numPlayers >= Setup.MIN_PLAYERS and numPlayers <= Setup.MAX_PLAYERS, "Threes needs 2 to 5 players")
	-- Seats nobody plays stay in the count, so a seat's number never changes, but they
	-- are dealt nothing and never get a turn.
	local away: { [number]: boolean } = {}
	local present = 0
	for p = 1, numPlayers do
		if absent and absent[p] then
			away[p] = true
		else
			present += 1
		end
	end
	assert(present >= Setup.MIN_PLAYERS, "Threes needs at least 2 players who are present")
	local config: Config = table.clone(Setup.DEFAULT_CONFIG)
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
		players[p] = { hand = {}, ups = {}, downs = {}, upsChosen = away[p] == true }
	end
	for _ = 1, config.downCount do
		for p = 1, numPlayers do
			if not away[p] then
				table.insert(players[p].downs, Cards.take(deck))
			end
		end
	end
	for _ = 1, config.upCount + config.handSize do
		for p = 1, numPlayers do
			if not away[p] then
				table.insert(players[p].hand, Cards.take(deck))
			end
		end
	end

	local state: GameState = {
		config = config,
		rng = rng,
		players = players,
		absent = away,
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
function Setup.chooseUps(state: GameState, p: number, cardIds: { number }): (boolean, Outcome)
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
		if seen[cardId] or not Cards.indexOfId(player.hand, cardId) then
			return refuse("InvalidCard")
		end
		seen[cardId] = true
	end
	for _, cardId in ipairs(cardIds) do
		table.insert(player.ups, Cards.take(player.hand, Cards.indexOfId(player.hand, cardId)))
	end
	player.upsChosen = true
	local events: { GameEvent } = { { type = "upsChosen", player = p } }
	return true, events
end

-- The three strongest cards (used when the setup timer runs out, and by bots).
function Setup.suggestUps(state: GameState, p: number): { number }
	local config = state.config
	local sorted = Cards.copyCards(state.players[p].hand)
	table.sort(sorted, function(a: Card, b: Card): boolean
		local sa, sb = Setup.strength(config, a.rank), Setup.strength(config, b.rank)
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

function Setup.allUpsChosen(state: GameState): boolean
	for _, player in ipairs(state.players) do
		if not player.upsChosen then
			return false
		end
	end
	return true
end

-- Ends setup. The player with the lowest hand card opens and must lead with it.
function Setup.beginPlay(state: GameState): (boolean, Outcome)
	if state.phase ~= "setup" then
		return refuse("NotSetupPhase")
	end
	for p in ipairs(state.players) do
		if not state.players[p].upsChosen then
			Setup.chooseUps(state, p, Setup.suggestUps(state, p))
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

return Setup
