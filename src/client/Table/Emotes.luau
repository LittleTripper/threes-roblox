--!strict
--[[
	Emotes — how a house animal reacts to what happens at the table.

	Each emote is a short movement written as a function of how far through it the
	animal is (0 at the start, 1 at the end), returning what to add to its resting
	pose. Animals plays them; Playback decides who does what when.

		happy    a hop                       you played something good
		sad      a slump forward             you had to take the pile
		cheer    both arms up, bouncing      you cleared the pile, or won
		gasp     a start backward            somebody laid four of a kind
		giggle   a shoulder-shaking chuckle  somebody else took a big pile
		shake    a slow shake of the head    you lost
		lean     a lean in over the table    somebody is turning a face-down card
		talk     a bob of the head           the animal is speaking (practice game)
		worry    a start and a look round    somebody else is down to their last card
]]

local AnimalRig = require(script.Parent.Parent.AnimalRig)

export type Emote = "happy" | "sad" | "cheer" | "gasp" | "giggle" | "shake" | "lean" | "talk" | "worry"

type Pose = AnimalRig.Pose

local Emotes = {}

local SECONDS: { [Emote]: number } = {
	happy = 0.8,
	sad = 1.4,
	cheer = 1.4,
	gasp = 0.9,
	giggle = 1.2,
	shake = 1.7,
	lean = 1.6,
	talk = 0.45,
	worry = 1.5,
}

local TAU = math.pi * 2

-- Rises from nothing, holds, and falls back to nothing: every emote starts and ends at rest.
local function swell(u: number): number
	return math.sin(u * math.pi)
end

local MOVES: { [Emote]: (u: number) -> Pose } = {
	happy = function(u: number): Pose
		return { lift = math.abs(math.sin(u * TAU)) * 0.45, tilt = math.sin(u * TAU * 2) * 0.12 }
	end,
	sad = function(u: number): Pose
		local s = swell(u)
		return { lean = math.rad(9) * s, pitch = -0.4 * s }
	end,
	cheer = function(u: number): Pose
		local s = swell(u) ^ 0.6
		local arms = math.rad(150) * s + math.rad(10) * math.sin(u * TAU * 3) * s
		return { armR = arms, armL = arms, lift = math.abs(math.sin(u * math.pi * 3)) * 0.3, pitch = 0.15 * s }
	end,
	gasp = function(u: number): Pose
		-- quick to start, slow to settle
		local s = math.sin(math.sqrt(u) * math.pi)
		local jump = math.sin(math.min(u * 3, 1) * math.pi)
		return {
			lift = 0.25 * jump,
			lean = math.rad(-6) * s,
			armR = math.rad(40) * s,
			armL = math.rad(40) * s,
			pitch = 0.2 * s,
		}
	end,
	giggle = function(u: number): Pose
		local s = swell(u)
		local shake = math.sin(u * TAU * 4)
		return { lift = math.abs(shake) * 0.08 * s, tilt = math.rad(6) * shake * s, pitch = -0.1 * s }
	end,
	shake = function(u: number): Pose
		local s = swell(u)
		return { yaw = 0.35 * math.sin(u * TAU * 3) * s, pitch = -0.15 * s }
	end,
	lean = function(u: number): Pose
		local s = swell(u)
		return { lean = math.rad(10) * s, pitch = -0.1 * s }
	end,
	worry = function(u: number): Pose
		-- sits back with a start, then looks one way and the other
		local s = swell(u)
		local start = math.sin(math.min(u * 4, 1) * math.pi)
		return {
			lean = math.rad(-5) * s,
			lift = 0.12 * start,
			yaw = 0.4 * math.sin(u * TAU * 1.5) * s,
			armR = math.rad(25) * s,
			armL = math.rad(25) * s,
		}
	end,
	talk = function(u: number): Pose
		-- one beat of chatter: the head lifts and dips; played again and again while speaking
		local s = swell(u)
		return { nod = 0.07 * s, pitch = 0.07 * math.sin(u * TAU), tilt = math.rad(2.5) * s }
	end,
}

-- One emote ready to play: how long it lasts, and what it adds to the resting pose when
-- it is `u` of the way through (0 to 1).
export type Move = { seconds: number, pose: (u: number) -> Pose }

function Emotes.move(emote: Emote): Move
	return { seconds = SECONDS[emote], pose = MOVES[emote] }
end

return Emotes
