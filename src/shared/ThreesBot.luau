--!strict
--[[
	ThreesBot — picks a move for a computer player.

	Used to fill empty seats and to play for a human whose turn timer ran out.
	It only looks at what a real player in that seat could see: its own hand
	and the pile.
]]

local Rules = require(script.Parent.ThreesRules)
local Types = require(script.Parent.Types)

type GameState = Types.GameState
type GameEvent = Types.GameEvent
type Rng = Types.Rng

export type Move = { kind: "play", cardIds: { number } } | { kind: "flip", slot: number } | { kind: "pickup" }

-- How often (out of 100) a bot plays a random legal number instead of its cheapest.
-- Without this, bots can repeat the same loop of plays forever.
local RANDOM_PLAY_PERCENT = 15

-- A 7 is ranked just above a king when choosing what to lead: worth holding, because
-- leading 7s over and over can stall a game.
local SEVEN_HOLD_VALUE = 12.5

local Bot = {}

function Bot.chooseUps(state: GameState, p: number): { number }
	return Rules.suggestUps(state, p)
end

function Bot.chooseMove(state: GameState, p: number, rng: Rng?): Move
	local config = state.config

	if Rules.stage(state, p) == "down" then
		local slots: { number } = {}
		for slot, card in ipairs(state.players[p].downs) do
			if card then
				table.insert(slots, slot)
			end
		end
		return { kind = "flip", slot = slots[if rng then rng(#slots) else 1] }
	end

	local legal = Rules.legalRanks(state, p)
	local ranks: { number } = {}
	for rank in legal do
		table.insert(ranks, rank)
	end
	if #ranks == 0 then
		return { kind = "pickup" }
	end
	table.sort(ranks)

	-- Cheapest legal number first: 2s and 10s are kept for when they are needed.
	local bestRank = ranks[1]
	if rng and #ranks > 1 and rng(100) <= RANDOM_PLAY_PERCENT then
		bestRank = ranks[rng(#ranks)]
	else
		local bestValue = math.huge
		for _, rank in ipairs(ranks) do
			local value = if rank == config.lowRank then SEVEN_HOLD_VALUE else Rules.strength(config, rank)
			if value < bestValue then
				bestRank, bestValue = rank, value
			end
		end
	end

	local cards = legal[bestRank]
	local ids: { number } = {}
	if bestRank == config.resetRank or bestRank == config.burnRank then
		ids[1] = cards[1].id -- never spend two specials at once
	else
		for i, card in ipairs(cards) do
			ids[i] = card.id
		end
	end
	return { kind = "play", cardIds = ids }
end

-- Applies a chosen move. Returns what the rules returned.
function Bot.apply(state: GameState, p: number, move: Move): (boolean, { GameEvent } | Types.Refusal)
	if move.kind == "play" then
		return Rules.play(state, p, move.cardIds)
	elseif move.kind == "flip" then
		return Rules.flipDown(state, p, move.slot)
	end
	return Rules.pickUp(state, p)
end

return Bot
