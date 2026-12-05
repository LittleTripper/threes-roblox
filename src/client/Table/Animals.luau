--!strict
--[[
	Animals — the house players, brought to life.

	They blink, breathe and sway, they watch whoever is playing, swing an arm to
	throw a card, hop when pleased and slump when not. AnimalRig does the moving.

	An animal only exists at a seat while it is playing there.
]]

local AnimalRig = require(script.Parent.Parent.AnimalRig)
local Emotes = require(script.Parent.Emotes)
local Scene = require(script.Parent.Scene)

local LOOK_RATE = 5 -- how quickly a head follows what it is watching
local LOOK_YAW_MAX = 0.85
local LOOK_UP_MAX, LOOK_DOWN_MAX = 0.3, 0.45
local TOWARD_YOU = 0.32 -- part of every look that stays turned to your seat, so no one shows you their back
local ARM_SECONDS = 0.45
local ARM_SWING = math.rad(58)
local BLINK_SECONDS = 0.12
local FIDGET_EVERY = NumberRange.new(7, 19) -- seconds between the small things an animal does by itself

export type Emote = Emotes.Emote

type Animal = {
	model: Model,
	rig: AnimalRig.Rig,
	yaw: number,
	pitch: number,
	arm: number, -- runs from 1 down to 0 while the card-throwing swing plays
	emote: Emotes.Move?, -- the reaction now playing, and how far through it is (0 to 1)
	emoteAt: number,
	blinkUntil: number,
	nextBlink: number,
	nextFidget: number, -- when it next does some small thing by itself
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
	local rig = AnimalRig.read(model)
	if not rig then
		animals[p] = nil
		return nil
	end
	local animal: Animal = {
		model = model,
		rig = rig,
		yaw = 0,
		pitch = 0,
		arm = 0,
		emote = nil,
		emoteAt = 0,
		blinkUntil = 0,
		nextBlink = os.clock() + 1 + math.random() * 4,
		nextFidget = os.clock() + FIDGET_EVERY.Min + math.random() * (FIDGET_EVERY.Max - FIDGET_EVERY.Min),
		seed = math.random() * 10,
	}
	animals[p] = animal
	-- a hat or an aura can arrive a moment after the animal itself
	model.DescendantAdded:Connect(function(descendant: Instance)
		if animals[p] == animal and descendant:IsA("BasePart") then
			AnimalRig.adopt(rig, descendant)
		end
	end)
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

-- Seat p's animal reacts (see Emotes). A new reaction replaces one still playing.
function Animals.emote(p: number, emote: Emotes.Emote)
	local animal = find(p)
	if animal then
		animal.emote = Emotes.move(emote)
		animal.emoteAt = 0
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
		local function hide(item: Instance)
			if item:IsA("BasePart") then
				item.LocalTransparencyModifier = 1
			elseif item:IsA("Decal") then -- (a part's pictures are hidden on their own)
				item.LocalTransparencyModifier = 1
			elseif item:IsA("ParticleEmitter") then
				item.Enabled = false -- your own aura would fill your view
			elseif item:IsA("Light") then
				item.Enabled = false
			end
		end
		for _, item in ipairs(own:GetDescendants()) do
			hide(item)
		end
		own.DescendantAdded:Connect(hide)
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
				local at = animal.rig.rest:PointToObjectSpace(target) - Vector3.new(0, animal.rig.eyeHeight, 0)
				local you = animal.rig.rest:PointToObjectSpace(yourEye)
				local toTarget, toYou = math.atan2(-at.X, -at.Z), math.atan2(-you.X, -you.Z)
				goalYaw = math.clamp(toTarget * (1 - TOWARD_YOU) + toYou * TOWARD_YOU, -LOOK_YAW_MAX, LOOK_YAW_MAX)
				local level = math.sqrt(at.X * at.X + at.Z * at.Z)
				goalPitch = math.clamp(math.atan2(at.Y, level), -LOOK_DOWN_MAX, LOOK_UP_MAX)
			end
			animal.yaw += (goalYaw - animal.yaw) * follow
			animal.pitch += (goalPitch - animal.pitch) * follow
			animal.arm = math.max(0, animal.arm - dt / ARM_SECONDS)

			-- left alone long enough, it does some small thing by itself; a reaction resets the wait
			if animal.emote then
				animal.nextFidget = now + FIDGET_EVERY.Min + math.random() * (FIDGET_EVERY.Max - FIDGET_EVERY.Min)
			elseif now > animal.nextFidget then
				animal.emote = Emotes.fidget()
				animal.emoteAt = 0
			end

			-- the reaction now playing, if any, is added to the resting pose
			local react: AnimalRig.Pose = {}
			local emote = animal.emote
			if emote then
				animal.emoteAt += dt / emote.seconds
				if animal.emoteAt >= 1 then
					animal.emote = nil
				else
					react = emote.pose(animal.emoteAt)
				end
			end

			local sway = math.sin(now * 0.8 + animal.seed)
			local breathe = math.sin(now * 1.7 + animal.seed)
			local throw = math.sin(animal.arm * math.pi) * ARM_SWING
			AnimalRig.apply(animal.rig, {
				lift = react.lift,
				lean = react.lean,
				sway = math.rad(1.2) * sway,
				nod = breathe * 0.025 + (react.nod or 0),
				yaw = animal.yaw + (react.yaw or 0),
				pitch = animal.pitch + (react.pitch or 0),
				tilt = math.rad(2.5) * sway + (react.tilt or 0),
				armR = math.max(throw, react.armR or 0),
				armL = react.armL,
			})

			if now > animal.nextBlink then
				animal.blinkUntil = now + BLINK_SECONDS
				animal.nextBlink = now + 2.2 + math.random() * 4.5
			end
			AnimalRig.blink(animal.rig, now < animal.blinkUntil)
		end
	end
end

return Animals
