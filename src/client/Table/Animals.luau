--!strict
--[[
	Animals — the house players, brought to life.

	Each animal is a handful of anchored meshes tagged with a Group attribute
	("head", "armR", "armL" or "body"). There is no rig: every frame each part is
	placed from its resting spot, so a head can turn, an arm can swing and the whole
	animal can hop. They blink, breathe and sway, and they watch whoever is playing.

	An animal only exists at a seat while it is playing there.
]]

local Scene = require(script.Parent.Scene)

local NECK = Vector3.new(0, 2.75, 0) -- the point a head turns about, in the animal's frame
local SHOULDER = Vector3.new(-0.95, 2.3, -0.15) -- and the point the playing arm swings about
local EYE_HEIGHT = 4

local LOOK_RATE = 5 -- how quickly a head follows what it is watching
local LOOK_YAW_MAX = 0.85
local LOOK_UP_MAX, LOOK_DOWN_MAX = 0.3, 0.45
local TOWARD_YOU = 0.32 -- part of every look that stays turned to your seat, so no one shows you their back
local ARM_SECONDS, HOP_SECONDS, SLUMP_SECONDS = 0.45, 0.8, 1.4
local ARM_SWING = math.rad(58)
local HOP_HEIGHT = 0.45
local SLUMP_LEAN = math.rad(9)
local BLINK_SECONDS = 0.12

export type Mood = "happy" | "sad"

type Piece = { part: BasePart, group: string, rel: CFrame, size: Vector3 }

type Animal = {
	model: Model,
	rest: CFrame,
	pieces: { Piece },
	eyes: Piece?,
	glints: BasePart?,
	yaw: number,
	pitch: number,
	arm: number, -- each of these runs from 1 down to 0 while its gesture plays
	hop: number,
	slump: number,
	blinkUntil: number,
	nextBlink: number,
	seed: number,
}

local Animals = {}

local animals: { [number]: Animal } = {}
local lookTargets: { [number]: Vector3 } = {}

local function find(p: number): Animal?
	local tableModel = Scene.tableModel
	local model = tableModel and tableModel:FindFirstChild("Bot" .. p)
	if not model or not model:IsA("Model") or not model.PrimaryPart then
		animals[p] = nil
		return nil
	end
	local known = animals[p]
	if known and known.model == model then
		return known
	end
	local rest = model:GetPivot()
	local animal: Animal = {
		model = model,
		rest = rest,
		pieces = {},
		eyes = nil,
		glints = nil,
		yaw = 0,
		pitch = 0,
		arm = 0,
		hop = 0,
		slump = 0,
		blinkUntil = 0,
		nextBlink = os.clock() + 1 + math.random() * 4,
		seed = math.random() * 10,
	}
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("BasePart") then
			local piece: Piece = {
				part = child,
				group = (child:GetAttribute("Group") :: string?) or "body",
				rel = rest:ToObjectSpace(child.CFrame),
				size = child.Size,
			}
			table.insert(animal.pieces, piece)
			if child.Name == "Eyes" then
				animal.eyes = piece
			elseif child.Name == "Glints" then
				animal.glints = child
			end
		end
	end
	animals[p] = animal
	return animal
end

-- Makes seat p's animal watch a point in the world (nil: look straight ahead).
function Animals.lookAt(p: number, point: Vector3?)
	lookTargets[p] = point :: any
end

-- The arm swing of throwing a card.
function Animals.gesture(p: number)
	local animal = find(p)
	if animal then
		animal.arm = 1
	end
end

-- "happy" hops; "sad" slumps forward.
function Animals.emote(p: number, mood: Mood)
	local animal = find(p)
	if animal then
		if mood == "happy" then
			animal.hop = 1
		else
			animal.slump = 1
		end
	end
end

function Animals.isAt(p: number): boolean
	return find(p) ~= nil
end

function Animals.forget()
	table.clear(animals)
	table.clear(lookTargets)
end

-- If you play as an animal it sits where your eyes are, so you alone do not see it.
local function hideOwn()
	local tableModel = Scene.tableModel
	local own = tableModel and tableModel:FindFirstChild("Bot" .. Scene.you)
	if own and not own:GetAttribute("HiddenFromOwner") then
		own:SetAttribute("HiddenFromOwner", true)
		for _, part in ipairs(own:GetDescendants()) do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = 1
			end
		end
	end
end

-- `yourEye` is where the local player's camera sits.
function Animals.step(dt: number, yourEye: Vector3)
	local now = os.clock()
	local follow = 1 - math.exp(-LOOK_RATE * dt)
	hideOwn()
	for p = 1, Scene.seatCount do
		local animal = if p ~= Scene.you then find(p) else nil
		if animal then
			local goalYaw, goalPitch = 0, 0
			local target = lookTargets[p]
			if target then
				local at = animal.rest:PointToObjectSpace(target) - Vector3.new(0, EYE_HEIGHT, 0)
				local you = animal.rest:PointToObjectSpace(yourEye)
				local toTarget, toYou = math.atan2(-at.X, -at.Z), math.atan2(-you.X, -you.Z)
				goalYaw = math.clamp(toTarget * (1 - TOWARD_YOU) + toYou * TOWARD_YOU, -LOOK_YAW_MAX, LOOK_YAW_MAX)
				local level = math.sqrt(at.X * at.X + at.Z * at.Z)
				goalPitch = math.clamp(math.atan2(at.Y, level), -LOOK_DOWN_MAX, LOOK_UP_MAX)
			end
			animal.yaw += (goalYaw - animal.yaw) * follow
			animal.pitch += (goalPitch - animal.pitch) * follow
			animal.arm = math.max(0, animal.arm - dt / ARM_SECONDS)
			animal.hop = math.max(0, animal.hop - dt / HOP_SECONDS)
			animal.slump = math.max(0, animal.slump - dt / SLUMP_SECONDS)

			local sway = math.sin(now * 0.8 + animal.seed)
			local breathe = math.sin(now * 1.7 + animal.seed)
			local hopping = animal.hop > 0
			local hop = if hopping then math.abs(math.sin(animal.hop * math.pi * 2)) * HOP_HEIGHT else 0
			local wobble = if hopping then math.sin(animal.hop * math.pi * 4) * 0.12 else 0
			local slump = math.sin(animal.slump * math.pi)

			local body = animal.rest
				* CFrame.new(0, hop, 0)
				* CFrame.Angles(-SLUMP_LEAN * slump, 0, math.rad(1.2) * sway)
			local head = body
				* CFrame.new(NECK + Vector3.new(0, breathe * 0.025, 0))
				* CFrame.Angles(0, animal.yaw, 0)
				* CFrame.Angles(animal.pitch - slump * 0.4, 0, math.rad(2.5) * sway + wobble)
				* CFrame.new(-NECK)
			local arm = body
				* CFrame.new(SHOULDER)
				* CFrame.Angles(math.sin(animal.arm * math.pi) * ARM_SWING, 0, 0)
				* CFrame.new(-SHOULDER)
			for _, piece in ipairs(animal.pieces) do
				local frame = if piece.group == "head" then head elseif piece.group == "armR" then arm else body
				piece.part.CFrame = frame * piece.rel
			end

			if now > animal.nextBlink then
				animal.blinkUntil = now + BLINK_SECONDS
				animal.nextBlink = now + 2.2 + math.random() * 4.5
			end
			local blinking = now < animal.blinkUntil
			local eyes = animal.eyes
			if eyes then
				eyes.part.Size = if blinking then eyes.size * Vector3.new(1, 0.1, 1) else eyes.size
			end
			local glints = animal.glints
			if glints then
				glints.Transparency = if blinking then 1 else 0
			end
		end
	end
end

return Animals
