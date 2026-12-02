--!strict
--[[
	Cards — small list helpers shared by the rules modules. Pure, no Roblox APIs.
]]

local Types = require(script.Parent.Parent.Types)

type Card = Types.Card
type PlayerState = Types.PlayerState

local Cards = {}

function Cards.indexOfId(list: { Card }, id: number): number?
	for i, card in ipairs(list) do
		if card.id == id then
			return i
		end
	end
	return nil
end

-- Removes and returns the card at `index` (the last card when nil). Errors if there is none.
function Cards.take(list: { Card }, index: number?): Card
	local card = if index then table.remove(list, index) else table.remove(list)
	assert(card, "no card to take")
	return card
end

function Cards.downsLeft(player: PlayerState): number
	local n = 0
	for _, card in ipairs(player.downs) do
		if card then
			n += 1
		end
	end
	return n
end

function Cards.copyCards(list: { Card }): { Card }
	local out: { Card } = table.create(#list)
	for i, card in ipairs(list) do
		out[i] = card
	end
	return out
end

-- A copy of a face-down row: a card, or false where the slot has been played.
function Cards.copyDowns(downs: { Card | false }): { Card | false }
	return table.clone(downs)
end

return Cards
