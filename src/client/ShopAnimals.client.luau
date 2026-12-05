--!strict
--[[
	ShopAnimals — the characters on show in the wardrobe shop, standing like people.

	Left alone they would all stand the same way, like puppets on a shelf. Here each
	one has a stance of its own, worked out from its name so it is the same every
	visit: turned a little this way or that, head cocked, one that waves, one with a
	paw on its hip, one that bounces. All of them breathe, blink and watch you walk in.

	Nothing is moved unless you are near enough to see it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Animal = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Animal"))

local AnimalRig = require(script.Parent:WaitForChild("AnimalRig"))

local LOBBY, SHOP, PREFIX = "ThreesLobby", "Shop", "Character_"
local NEAR = 110 -- studs from the shop within which the animals are alive
local LOOK_RATE = 4
local LOOK_YAW_MAX, LOOK_UP_MAX, LOOK_DOWN_MAX = 0.8, 0.25, 0.4
local SEARCH_SECONDS = 2 -- how often to look for animals that have streamed in or out
local BLINK_SECONDS = 0.12
local WAVE_UP = math.rad(150) -- an arm lifted to wave
local HIP = math.rad(-18) -- an arm drawn back a little, paw on hip

type Habit = "wave" | "bounce" | "sway" | "still"

type Actor = {
	rig: AnimalRig.Rig,
	seed: number,
	turn: number,
	tilt: number,
	habit: Habit,
	leftHanded: boolean,
	yaw: number,
	pitch: number,
	blinkUntil: number,
	nextBlink: number,
}

local HABITS: { Habit } = { "wave", "sway", "bounce", "still", "sway" }

local player = Players.LocalPlayer
local actors: { [Model]: Actor } = {}

-- The same stance for the same character every time: its name picks it.
local function cast(model: Model): Actor?
	local rig = AnimalRig.read(model)
	if not rig then
		return nil
	end
	local sum = 0
	for i = 1, #model.Name do
		sum += string.byte(model.Name, i) * i
	end
	local random = Random.new(sum)
	return {
		rig = rig,
		seed = random:NextNumber(0, 10),
		turn = math.rad(random:NextNumber(-24, 24)),
		tilt = math.rad(random:NextNumber(-7, 7)),
		habit = HABITS[random:NextInteger(1, #HABITS)],
		leftHanded = random:NextNumber() < 0.5,
		yaw = 0,
		pitch = 0,
		blinkUntil = 0,
		nextBlink = os.clock() + random:NextNumber(0.5, 4),
	}
end

local function shop(): Instance?
	local lobby = workspace:FindFirstChild(LOBBY)
	return lobby and lobby:FindFirstChild(SHOP)
end

local function search()
	local room = shop()
	for model in actors do
		if not model:IsDescendantOf(workspace) then
			actors[model] = nil
		end
	end
	if not room then
		return
	end
	for _, child in ipairs(room:GetChildren()) do
		if child:IsA("Model") and string.sub(child.Name, 1, #PREFIX) == PREFIX and not actors[child] then
			local actor = cast(child)
			if actor then
				actors[child] = actor
			end
		end
	end
end

local sinceSearch = SEARCH_SECONDS

RunService.Heartbeat:Connect(function(dt: number)
	sinceSearch += dt
	if sinceSearch >= SEARCH_SECONDS then
		sinceSearch = 0
		search()
	end
	local camera = workspace.CurrentCamera
	if not camera or next(actors) == nil then
		return
	end
	local eye = camera.CFrame.Position
	local body = player.Character and Animal.bodyOf(player.Character)
	local head = body and body:FindFirstChild("Head")
	-- they watch you, not the camera; from the shop's own screen there is no difference
	local watched = if head and head:IsA("BasePart") then head.Position else eye
	local now = os.clock()
	local follow = 1 - math.exp(-LOOK_RATE * dt)

	for _, actor in actors do
		local rig = actor.rig
		if (rig.rest.Position - eye).Magnitude <= NEAR then
			local stance = rig.rest * CFrame.Angles(0, actor.turn, 0)
			local at = stance:PointToObjectSpace(watched) - Vector3.new(0, rig.eyeHeight, 0)
			local level = math.sqrt(at.X * at.X + at.Z * at.Z)
			local goalYaw = math.clamp(math.atan2(-at.X, -at.Z), -LOOK_YAW_MAX, LOOK_YAW_MAX)
			local goalPitch = math.clamp(math.atan2(at.Y, level), -LOOK_DOWN_MAX, LOOK_UP_MAX)
			actor.yaw += (goalYaw - actor.yaw) * follow
			actor.pitch += (goalPitch - actor.pitch) * follow

			local t = now + actor.seed
			local breathe = math.sin(t * 1.7)
			local slow = math.sin(t * 0.8)
			local pose: AnimalRig.Pose = {
				turn = actor.turn,
				sway = math.rad(1.2) * slow,
				nod = breathe * 0.025,
				yaw = actor.yaw,
				pitch = actor.pitch,
				tilt = actor.tilt + math.rad(2) * slow,
			}
			local arm = 0
			if actor.habit == "wave" then
				-- a wave every few seconds: up, three shakes, down
				local beat = (t % 7) / 1.8
				if beat < 1 then
					local raised = math.sin(beat * math.pi) ^ 0.5
					arm = WAVE_UP * raised + math.rad(14) * math.sin(beat * math.pi * 6) * raised
				end
			elseif actor.habit == "bounce" then
				pose.lift = math.abs(math.sin(t * 2.4)) * 0.12
			elseif actor.habit == "sway" then
				pose.sway = math.rad(4) * slow
				arm = HIP
			end
			if actor.leftHanded then
				pose.armL = arm
			else
				pose.armR = arm
			end
			AnimalRig.apply(rig, pose)

			if now > actor.nextBlink then
				actor.blinkUntil = now + BLINK_SECONDS
				actor.nextBlink = now + 2.2 + math.random() * 4.5
			end
			AnimalRig.blink(rig, now < actor.blinkUntil)
		end
	end
end)
