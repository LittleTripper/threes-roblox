--!strict
--[[
	Walkers — brings every walking animal to life on this client.

	The server builds each player's animal with joints but no animation (shared
	Animal.walker), and its Humanoid moves it about. Every frame this script poses the
	joints of the body the character carries from what it is doing, so nothing is sent
	to anybody: every client does the same sums from what it can already see.

	  walking  the legs swing with the distance covered (so feet do not slide), each
	           knee lifting its foot as it comes through, the arms swinging against the
	           legs with a bend at the elbow; the body bobs twice a stride, leans into
	           the walk and twists a little at the hips; the head steadies against it
	  standing breathing, a glance about now and then, the tail swaying
	  turning  the head leads into the turn
	  jumping  legs tucked, arms out; a landing dips the knees
	  sitting  thighs forward, shins down, paws in the lap, the body raised to rest on
	           the seat (Roblox sets the root itself on it)
	  always   blinking; the tail wagging, its tip following a moment behind
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Animal = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Animal"))

-- walking
local STRIDE_STUDS = 2.9 -- studs covered in one full stride (two steps) at walking scale
local HIP_SWING = 0.62 -- radians each thigh swings either way
local KNEE_LIFT = 1.15 -- radians a knee bends as its foot comes through
local KNEE_SOFT = 0.12 -- radians the knees stay bent while walking at all
local ARM_SWING = 0.5 -- radians each arm swings either way
local ELBOW_REST, ELBOW_WALK = 0.18, 0.4 -- radians an elbow is bent standing, and walking
local ARM_OUT = 0.1 -- radians the arms hang out from the body
local BOB = 0.07 -- studs the body rises as the legs pass, twice a stride
local LEAN = 0.13 -- radians it leans into a walk
local TWIST = 0.09 -- radians the hips turn with each step
local SWAY = 0.045 -- radians it rocks side to side with each step
-- standing
local BREATH = 0.018 -- studs
local GLANCE_EVERY = NumberRange.new(2.5, 5.5) -- seconds between looks about, standing still
local GLANCE_YAW, GLANCE_PITCH = 0.55, 0.16 -- radians, at most
local STILL_FOR_GLANCES = 1.5 -- seconds standing before it starts to look about
local TURN_LEAD = 0.16 -- how far the head turns into a turn, per radian a second
local TURN_LEAD_MAX = 0.45
-- jumping and landing
local TUCK_HIP, TUCK_KNEE = 0.55, 1.0
local AIR_ARMS = 0.95 -- radians the arms fly out in the air
local LAND_DIP, LAND_SECONDS = 0.16, 0.22 -- studs the body dips on landing, and for how long
-- sitting
local SIT_HIP, SIT_KNEE = 1.5, 1.5
local SIT_ARM, SIT_ELBOW = 0.3, 0.75
-- the tail
local WAG_SPEED = 2.6 -- radians a second
local WAG, WAG_WALKING = 0.22, 0.35 -- radians either way, standing and walking
local TAIL_UP_WALKING = 0.25
local TIP_LAG = 0.9 -- radians of wag the tip runs behind
-- blinking
local BLINK_EVERY = NumberRange.new(2.4, 6)
local BLINK_SECONDS = 0.12

local SETTLE = 10 -- how quickly a pose follows what the animal is doing, per second
local FAR = 150 -- studs: animals further off than this are left as they are
local HIDDEN = "ThreesShown" -- Looks marks parts it has hidden with this (see Looks.setHidden)

type Walker = {
	root: BasePart,
	humanoid: Humanoid,
	body: Model?, -- nil until it has streamed in
	watch: RBXScriptConnection, -- for the body coming, going or being changed
	head: BasePart?,
	joints: { [string]: Motor6D },
	eyes: Decal?,
	lids: Decal?,
	phase: number,
	stride: number, -- 0 standing to 1 at full speed
	sitting: number,
	perch: number, -- studs the body is raised to rest on what it sits on
	airborne: number,
	landed: number, -- seconds since touching down, while that matters
	wasAirborne: boolean,
	still: number, -- seconds standing still
	glanceYaw: number,
	glancePitch: number,
	nextGlance: number,
	headYaw: number,
	lastFacing: number,
	seed: number,
	nextBlink: number,
	blinkUntil: number,
}

local walkers: { [Model]: Walker } = {}
local random = Random.new()

local function facingOf(root: BasePart): number
	local look = root.CFrame.LookVector
	return math.atan2(-look.X, -look.Z)
end

-- Finds the joints and the face of the body a walker carries (none while it has none).
local function attach(walker: Walker, body: Model?)
	walker.body = body
	table.clear(walker.joints)
	walker.head, walker.eyes, walker.lids = nil, nil, nil
	if not body then
		return
	end
	local motors: { [string]: Motor6D } = {}
	for _, item in ipairs(body:GetDescendants()) do
		if item:IsA("Motor6D") then
			motors[item.Name] = item
		end
	end
	for key: string, name: string in Animal.JOINTS :: { [string]: string } do
		walker.joints[key] = motors[name]
	end
	local head = body:FindFirstChild("Head")
	local eyes, lids = head and head:FindFirstChild("Eyes"), head and head:FindFirstChild("Lids")
	walker.head = if head and head:IsA("BasePart") then head else nil
	walker.eyes = if eyes and eyes:IsA("Decal") then eyes else nil
	walker.lids = if lids and lids:IsA("Decal") then lids else nil
end

local function adopt(model: Instance)
	if not model:IsA("Model") or walkers[model] then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 5)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local link = model:WaitForChild(Animal.BODY, 5)
	if not (root and root:IsA("BasePart") and humanoid and link and link:IsA("ObjectValue")) then
		return
	end
	if walkers[model] or not CollectionService:HasTag(model, Animal.WALKER_TAG) then
		return -- adopted, or gone, while this waited
	end
	local now = os.clock()
	local walker: Walker = {
		root = root,
		humanoid = humanoid,
		body = nil,
		watch = link:GetPropertyChangedSignal("Value"):Connect(function()
			local current = walkers[model]
			if current then
				attach(current, Animal.bodyOf(model))
			end
		end),
		head = nil,
		joints = {},
		eyes = nil,
		lids = nil,
		phase = 0,
		stride = 0,
		sitting = 0,
		perch = 0,
		airborne = 0,
		landed = math.huge,
		wasAirborne = false,
		still = 0,
		glanceYaw = 0,
		glancePitch = 0,
		nextGlance = now + random:NextNumber(GLANCE_EVERY.Min, GLANCE_EVERY.Max),
		headYaw = 0,
		lastFacing = facingOf(root),
		seed = random:NextNumber(0, 10),
		nextBlink = now + random:NextNumber(BLINK_EVERY.Min, BLINK_EVERY.Max),
		blinkUntil = 0,
	}
	attach(walker, Animal.bodyOf(model))
	walkers[model] = walker
end

local function forget(model: Model)
	local walker = walkers[model]
	if walker then
		walker.watch:Disconnect()
		walkers[model] = nil
	end
end

CollectionService:GetInstanceAddedSignal(Animal.WALKER_TAG):Connect(function(model: Instance)
	task.spawn(adopt, model)
end)
CollectionService:GetInstanceRemovedSignal(Animal.WALKER_TAG):Connect(function(model: Instance)
	forget(model :: Model)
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

-- An angle brought into -pi..pi.
local function wrapped(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function animate(walker: Walker, dt: number, now: number, follow: number)
	local root, humanoid = walker.root, walker.humanoid
	local scale = Animal.WALK_SCALE

	-- what it is doing
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
	local sits = humanoid.Sit
	local walking = if sits or not grounded then 0 else math.clamp(speed / math.max(humanoid.WalkSpeed, 1), 0, 1.2)
	walker.stride += (walking - walker.stride) * follow
	walker.sitting += ((if sits then 1 else 0) - walker.sitting) * follow
	-- the root sits on the seat's top; the body rests on it by the bottom of its torso
	local seat = humanoid.SeatPart
	local perch = 0
	if seat then
		local top = seat.CFrame * Vector3.new(0, seat.Size.Y / 2, 0)
		perch = (top - root.Position):Dot(root.CFrame.UpVector) + Animal.SEAT_BELOW_ROOT
	end
	walker.perch += (perch - walker.perch) * follow
	walker.airborne += ((if grounded or sits then 0 else 1) - walker.airborne) * follow
	if grounded and walker.wasAirborne then
		walker.landed = 0
	end
	walker.wasAirborne = not grounded and not sits
	walker.landed += dt
	walker.phase = (walker.phase + speed / (STRIDE_STUDS * scale) * 2 * math.pi * dt) % (2 * math.pi)
	walker.still = if walking < 0.05 and not sits then walker.still + dt else 0

	-- turning: the head leads
	local facing = facingOf(root)
	local turnRate = if dt > 0 then wrapped(facing - walker.lastFacing) / dt else 0
	walker.lastFacing = facing
	local lead = math.clamp(turnRate * TURN_LEAD, -TURN_LEAD_MAX, TURN_LEAD_MAX)

	-- standing still: a look about now and then
	if walker.still > STILL_FOR_GLANCES and now >= walker.nextGlance then
		walker.glanceYaw = random:NextNumber(-GLANCE_YAW, GLANCE_YAW) * (if random:NextNumber() < 0.3 then 0 else 1)
		walker.glancePitch = random:NextNumber(-GLANCE_PITCH * 0.4, GLANCE_PITCH)
		walker.nextGlance = now + random:NextNumber(GLANCE_EVERY.Min, GLANCE_EVERY.Max)
	elseif walker.still <= STILL_FOR_GLANCES then
		walker.glanceYaw, walker.glancePitch = 0, 0
	end
	local slow = follow * 0.35
	walker.headYaw += (walker.glanceYaw + lead - walker.headYaw) * slow

	local stride, sitting, air = walker.stride, walker.sitting, walker.airborne
	local standing = (1 - sitting) * (1 - air)
	local phase = walker.phase
	local swing = math.sin(phase)
	local dip = if walker.landed < LAND_SECONDS then math.sin(walker.landed / LAND_SECONDS * math.pi) else 0
	local breath = math.sin(now * 2 + walker.seed)

	-- legs: the knee lifts as the foot comes forward (the thigh's swing is rising)
	for _, side in ipairs({ "R", "L" }) do
		local sign = if side == "R" then 1 else -1
		local hip = swing * sign * HIP_SWING * stride * standing
		local coming = math.max(0, math.cos(phase) * sign)
		local knee = (coming * KNEE_LIFT + KNEE_SOFT) * stride * standing
		hip += TUCK_HIP * air + SIT_HIP * sitting + dip * 0.35
		knee += TUCK_KNEE * air + SIT_KNEE * sitting + dip * 0.7
		turn(walker, "hip" .. side, CFrame.Angles(hip, 0, 0))
		turn(walker, "knee" .. side, CFrame.Angles(-knee, 0, 0))

		-- arms swing against the leg on their own side
		local arm = -swing * sign * ARM_SWING * stride * standing + SIT_ARM * sitting + 0.25 * air
		local elbow = ELBOW_REST + (ELBOW_WALK - ELBOW_REST) * stride + math.max(0, arm) * 0.5 + SIT_ELBOW * sitting
		local out = (ARM_OUT + AIR_ARMS * air) * sign
		turn(walker, "shoulder" .. side, CFrame.Angles(arm, 0, -out))
		turn(walker, "elbow" .. side, CFrame.Angles(elbow, 0, 0))
	end

	-- body: bob as the legs pass, lean into the walk, twist and rock with each step
	local rise = (math.cos(2 * phase) * BOB * stride + breath * BREATH - dip * LAND_DIP) * standing
	turn(
		walker,
		"waist",
		CFrame.new(0, rise * scale + walker.perch, 0)
			* CFrame.Angles(-LEAN * stride * standing, swing * TWIST * stride, swing * SWAY * stride)
	)
	-- head: steadies against the body's lean and twist, leads into turns, looks about
	turn(
		walker,
		"neck",
		CFrame.Angles(
			LEAN * 0.6 * stride + walker.glancePitch * (1 - stride) + breath * 0.015,
			walker.headYaw - swing * TWIST * 0.8 * stride,
			-swing * SWAY * 0.6 * stride
		)
	)
	-- tail: a wag, the tip a moment behind, lifted when walking
	local wagSize = WAG + (WAG_WALKING - WAG) * stride
	local wagAt = now * WAG_SPEED * (1 + stride) + walker.seed
	turn(walker, "tail", CFrame.Angles(-TAIL_UP_WALKING * stride - 0.3 * air, math.sin(wagAt) * wagSize, 0))
	turn(walker, "tailTip", CFrame.Angles(0.1 * stride, math.sin(wagAt - TIP_LAG) * wagSize * 1.2, 0))

	blink(walker, now)
end

RunService.Heartbeat:Connect(function(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye, now = camera.CFrame.Position, os.clock()
	local follow = 1 - math.exp(-SETTLE * dt)
	for model, walker in walkers do
		local body = walker.body
		if not model.Parent then
			forget(model)
		elseif body and body.Parent and (walker.root.Position - eye).Magnitude <= FAR then
			animate(walker, dt, now, follow)
		end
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
