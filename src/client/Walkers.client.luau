--!strict
--[[
	Walkers — brings every walking animal to life on this client.

	The server builds each player's animal with joints but no animation (shared
	Animal.walker), and its Humanoid moves it about. This script swings the legs and
	arms in step with how fast it is going, bobs and leans the body, folds the legs
	when it sits, throws the arms up in a jump, wags the tail and blinks. Nothing here
	is sent to anybody: every client does the same sums from what it can already see.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Animal = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Animal"))

local STEPS_PER_STUD = 0.95 -- radians of stride for each stud walked
local STRIDE = 0.85 -- radians a leg swings each way at full speed
local ARM_SHARE = 0.7 -- how much of a leg's swing the opposite arm makes
local ARM_OUT = 0.14 -- radians the arms hang out from the body
local BOB = 0.09 -- studs the body rises twice a stride
local LEAN = 0.12 -- radians it leans into a walk
local SETTLE = 10 -- how quickly a pose follows what the animal is doing, per second
local SIT_LEGS, SIT_ARMS = 1.45, 0.45 -- radians forward when sitting
local JUMP_ARMS = 1.1 -- radians the arms fly out in the air
local BLINK_EVERY = NumberRange.new(2.4, 6)
local BLINK_SECONDS = 0.12
local FAR = 150 -- studs: animals further off than this stand still
local HIDDEN = "ThreesShown" -- Looks marks parts it has hidden with this (see Looks.setHidden)

type Walker = {
	root: BasePart,
	humanoid: Humanoid,
	head: BasePart?,
	joints: { [string]: Motor6D },
	eyes: Decal?,
	lids: Decal?,
	phase: number,
	stride: number, -- 0 standing to 1 at full speed
	sitting: number,
	airborne: number,
	seed: number,
	nextBlink: number,
	blinkUntil: number,
}

local walkers: { [Model]: Walker } = {}
local random = Random.new()

local function adopt(model: Instance)
	if not model:IsA("Model") or walkers[model] then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 5)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return
	end
	local joints: { [string]: Motor6D } = {}
	for key: string, name: string in Animal.JOINTS :: { [string]: string } do
		local motor = model:FindFirstChild(name, true)
		if motor and motor:IsA("Motor6D") then
			joints[key] = motor
		end
	end
	local head = model:FindFirstChild("Head")
	local eyes, lids = head and head:FindFirstChild("Eyes"), head and head:FindFirstChild("Lids")
	walkers[model] = {
		root = root,
		humanoid = humanoid,
		head = if head and head:IsA("BasePart") then head else nil,
		joints = joints,
		eyes = if eyes and eyes:IsA("Decal") then eyes else nil,
		lids = if lids and lids:IsA("Decal") then lids else nil,
		phase = 0,
		stride = 0,
		sitting = 0,
		airborne = 0,
		seed = random:NextNumber(0, 10),
		nextBlink = os.clock() + random:NextNumber(BLINK_EVERY.Min, BLINK_EVERY.Max),
		blinkUntil = 0,
	}
end

CollectionService:GetInstanceAddedSignal(Animal.WALKER_TAG):Connect(function(model: Instance)
	task.spawn(adopt, model)
end)
CollectionService:GetInstanceRemovedSignal(Animal.WALKER_TAG):Connect(function(model: Instance)
	walkers[model :: Model] = nil
end)
for _, model in ipairs(CollectionService:GetTagged(Animal.WALKER_TAG)) do
	task.spawn(adopt, model)
end

local function turn(walker: Walker, key: string, pose: CFrame)
	local motor = walker.joints[key]
	if motor then
		motor.Transform = pose
	end
end

local function blink(walker: Walker, now: number)
	local eyes, lids, head = walker.eyes, walker.lids, walker.head
	if not (eyes and lids and head) or head:GetAttribute(HIDDEN) ~= nil then
		return -- no eyes to shut, or the whole animal is hidden (it is sitting at a table)
	end
	if now >= walker.nextBlink then
		walker.blinkUntil = now + BLINK_SECONDS
		walker.nextBlink = now + random:NextNumber(BLINK_EVERY.Min, BLINK_EVERY.Max)
	end
	local shut = now < walker.blinkUntil
	eyes.Transparency = if shut then 1 else 0
	lids.Transparency = if shut then 0 else 1
end

RunService.Heartbeat:Connect(function(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye, now = camera.CFrame.Position, os.clock()
	local follow = 1 - math.exp(-SETTLE * dt)
	for model, walker in walkers do
		local root, humanoid = walker.root, walker.humanoid
		if not model.Parent then
			walkers[model] = nil
			continue
		elseif (root.Position - eye).Magnitude > FAR then
			continue
		end
		local velocity = root.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		local sits = humanoid.Sit
		local walking = if sits or not grounded then 0 else math.clamp(speed / math.max(humanoid.WalkSpeed, 1), 0, 1.2)
		walker.stride += (walking - walker.stride) * follow
		walker.sitting += ((if sits then 1 else 0) - walker.sitting) * follow
		walker.airborne += ((if grounded or sits then 0 else 1) - walker.airborne) * follow
		walker.phase += speed * STEPS_PER_STUD * dt

		local stride, sitting, air = walker.stride, walker.sitting, walker.airborne
		local swing = math.sin(walker.phase) * STRIDE * stride
		local breath = math.sin(now * 2 + walker.seed)
		local legs = SIT_LEGS * sitting
		local arms = SIT_ARMS * sitting
		local out = ARM_OUT + JUMP_ARMS * air

		turn(walker, "hipR", CFrame.Angles(swing + legs, 0, 0))
		turn(walker, "hipL", CFrame.Angles(-swing + legs, 0, 0))
		turn(walker, "shoulderR", CFrame.Angles(-swing * ARM_SHARE + arms, 0, -out))
		turn(walker, "shoulderL", CFrame.Angles(swing * ARM_SHARE + arms, 0, out))
		turn(
			walker,
			"waist",
			CFrame.new(0, math.abs(math.sin(walker.phase)) * BOB * stride + breath * 0.015, 0)
				* CFrame.Angles(-LEAN * stride, 0, math.sin(walker.phase) * 0.05 * stride)
		)
		turn(walker, "neck", CFrame.Angles(LEAN * 0.7 * stride + breath * 0.02, 0, 0))
		turn(walker, "tail", CFrame.Angles(0.25 * air, math.sin(now * 3.1 + walker.seed) * (0.18 + 0.3 * stride), 0))
		blink(walker, now)
	end
end)

-- The camera follows your animal as it would an avatar.
local function follow(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 5)
	local camera = workspace.CurrentCamera
	-- (also while another screen holds the camera: it must find your animal when it lets go)
	if humanoid and humanoid:IsA("Humanoid") and camera then
		camera.CameraSubject = humanoid
	end
end

local player = Players.LocalPlayer
player.CharacterAdded:Connect(follow)
if player.Character then
	task.spawn(follow, player.Character)
end
