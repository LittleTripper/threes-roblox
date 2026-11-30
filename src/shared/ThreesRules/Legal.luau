--!strict
--[[
	Legal — what may be played right now. The house rules for special cards live in
	canPlayRank. Pure, no Roblox APIs.
]]

local Types = require(script.Parent.Parent.Types)
local Cards = require(script.Parent.Cards)

type Card = Types.Card
type GameState = Types.GameState
type Refusal = Types.Refusal
type Stage = Types.Stage

local Legal = {}

function Legal.topCard(state: GameState): Card?
	return state.pile[#state.pile]
end

-- Can a card of this rank go on the pile right now?
function Legal.canPlayRank(state: GameState, rank: number): boolean
	local config = state.config
	if state.openingRank then
		return rank == state.openingRank
	end
	if rank == config.resetRank or rank == config.burnRank then
		return true
	end
	local top = Legal.topCard(state)
	if not top or top.rank == config.resetRank then
		return true
	end
	if top.rank == config.lowRank then
		return rank <= config.lowRank
	end
	return rank >= top.rank
end

-- "hand": play from hand.  "down": must flip a down card.  "done": no cards.
function Legal.stage(state: GameState, p: number): Stage
	local player = state.players[p]
	if #player.hand > 0 then
		return "hand"
	elseif Cards.downsLeft(player) > 0 then
		return "down"
	end
	return "done"
end

-- { [rank] = { cards in hand of that rank } } for every rank that is legal now.
function Legal.legalRanks(state: GameState, p: number): { [number]: { Card } }
	local out: { [number]: { Card } } = {}
	for _, card in ipairs(state.players[p].hand) do
		if Legal.canPlayRank(state, card.rank) then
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

function Legal.hasLegalPlay(state: GameState, p: number): boolean
	return next(Legal.legalRanks(state, p)) ~= nil
end

function Legal.canPickUp(state: GameState, p: number): boolean
	if state.phase ~= "play" or state.turn ~= p then
		return false
	end
	if #state.pile == 0 or Legal.stage(state, p) ~= "hand" then
		return false
	end
	return state.config.voluntaryPickup or not Legal.hasLegalPlay(state, p)
end

-- Why a rank can't be played, as a key the UI turns into a friendly sentence.
function Legal.whyNot(state: GameState, rank: number): Refusal?
	if Legal.canPlayRank(state, rank) then
		return nil
	end
	if state.openingRank then
		return "MustOpenWithLowest"
	end
	local top = Legal.topCard(state)
	if top and top.rank == state.config.lowRank then
		return "SevenNeedsLower"
	end
	return "TooLow"
end

return Legal
