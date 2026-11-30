--!nonstrict
--[[
	ThreesBot — picks a move for a computer player.

	Used to fill empty seats, to give solo players a game, and as the scripted
	opponents in the tutorial. It only looks at what a real player in that seat
	could see (its own hand and the pile).

	Returns one of:
		{ kind = "play",   cardIds = { ... } }
		{ kind = "pickup" }
		{ kind = "flip",   slot = n }
]]

local Bot = {}

function Bot.chooseUps(Rules, state, p)
	return Rules.suggestUps(state, p)
end

function Bot.chooseMove(Rules, state, p, rng)
	local config = state.config
	local stage = Rules.stage(state, p)

	if stage == "down" then
		local slots = {}
		for slot, card in ipairs(state.players[p].downs) do
			if card then
				table.insert(slots, slot)
			end
		end
		return { kind = "flip", slot = slots[rng and rng(#slots) or 1] }
	end

	local legal = Rules.legalRanks(state, p)
	if next(legal) == nil then
		return { kind = "pickup" }
	end

	-- Cheapest legal rank first: keep 2s and 10s for when they're needed.
	-- A 7 is worth holding too: leading it over and over can stall a game.
	-- A small random element stops bots from ever repeating a loop forever.
	local ranks = {}
	for rank in pairs(legal) do
		table.insert(ranks, rank)
	end
	table.sort(ranks)
	local bestRank, bestStrength
	if rng and #ranks > 1 and rng(100) <= 15 then
		bestRank = ranks[rng(#ranks)]
	else
		for _, rank in ipairs(ranks) do
			local strength = Rules.strength(config, rank)
			if rank == config.lowRank then
				strength = 12.5
			end
			if bestStrength == nil or strength < bestStrength then
				bestRank, bestStrength = rank, strength
			end
		end
	end

	local cards = legal[bestRank]
	local ids = {}
	local isSpecial = bestRank == config.resetRank or bestRank == config.burnRank
	if isSpecial then
		ids[1] = cards[1].id -- never waste two specials at once
	else
		for i, card in ipairs(cards) do
			ids[i] = card.id
		end
	end
	return { kind = "play", cardIds = ids }
end

-- Applies a chosen move. Returns ok, events.
function Bot.apply(Rules, state, p, move)
	if move.kind == "play" then
		return Rules.play(state, p, move.cardIds)
	elseif move.kind == "flip" then
		return Rules.flipDown(state, p, move.slot)
	end
	return Rules.pickUp(state, p)
end

return Bot
