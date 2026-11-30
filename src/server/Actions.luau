--!strict
--[[
	Actions — turns what a client sent into a rules action.

	Nothing a client sends is trusted. The rules module assumes its arguments
	have the right types, so every payload is checked here first; whether the
	move is allowed is then up to the rules.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Rules = require(shared.ThreesRules)
local Types = require(shared.Types)

type GameState = Types.GameState
type GameEvent = Types.GameEvent

local MAX_IDS = 6 -- most card ids any action carries (setup sends 3, a play at most 4)

local Actions = {}

-- A list of whole-number card ids from an untrusted payload, or nil if it is anything else.
local function cleanIds(payload: unknown): { number }?
	if typeof(payload) ~= "table" then
		return nil
	end
	local list = payload :: { unknown }
	local ids: { number } = {}
	for i = 1, MAX_IDS do
		local value = list[i]
		if value == nil then
			break
		end
		if typeof(value) ~= "number" or value % 1 ~= 0 then
			return nil
		end
		ids[i] = value
	end
	return ids
end

-- A whole number from an untrusted payload, or nil.
local function cleanSlot(payload: unknown): number?
	if typeof(payload) == "number" and payload % 1 == 0 then
		return payload
	end
	return nil
end

-- Runs a rules action for a seated player. Returns nil when the payload is malformed.
function Actions.apply(
	state: GameState,
	p: number,
	kind: string,
	payload: unknown
): (boolean?, ({ GameEvent } | Types.Refusal)?)
	if kind == "chooseUps" or kind == "play" then
		local ids = cleanIds(payload)
		if not ids then
			return nil, nil
		elseif kind == "chooseUps" then
			return Rules.chooseUps(state, p, ids)
		end
		return Rules.play(state, p, ids)
	elseif kind == "flip" then
		local slot = cleanSlot(payload)
		if not slot then
			return nil, nil
		end
		return Rules.flipDown(state, p, slot)
	elseif kind == "pickup" then
		return Rules.pickUp(state, p)
	end
	return nil, nil
end

return Actions
