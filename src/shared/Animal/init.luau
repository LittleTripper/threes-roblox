--!strict
--[[
	Animal — builds an animal from the character kit: the one you walk about as, the one
	that sits at a card table, and the still ones the shop shows.

	The kit (ReplicatedStorage.ThreesCharacterKit, made by art/character_kit.py) is a
	handful of plain low-poly pieces standing as one animal: feet on the ground at the
	origin, face toward -Z. Everything that tells two animals apart is painted on: each
	piece takes a colour, and pictures (Animal/Pictures) are laid over it as Decals.

	A Decal shows on every triangle of its part, front and back alike, so the painted
	pieces (head, ears, torso) each come as two parts: the front half, which keeps the
	plain name and carries the face or the print, and a "Back" half.

		local figure = Animal.seat(Animal.Presets.of("rusty")) -- anchored, for a chair
		local walker = Animal.walker(look) -- jointed, with a Humanoid, to be a Character

	A seated animal is posed by the client's AnimalRig, which reads the Group on each
	part and the joints written on the model. A walker is moved by its Humanoid and
	animated by the client's Walkers through the Motor6Ds named in JOINTS.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(script.Parent.Catalog)
local Types = require(script.Parent.Types)
local Pictures = require(script.Pictures)
local Presets = require(script.Presets)

type Look = Types.AnimalLook

local Animal = {}

Animal.Presets = Presets
Animal.Pictures = Pictures
Animal.KIT = "ThreesCharacterKit"
Animal.WALKER_TAG = "ThreesWalker" -- on every animal that walks, for the client to animate
Animal.WALK_SCALE = 1.3 -- about as tall as a Roblox avatar
Animal.SEAT_SCALE = 1.5 -- a little bigger in a chair, to sit well at a card table

-- The names of a walker's joints (Motor6Ds), all under the part they move.
Animal.JOINTS = {
	waist = "Waist",
	neck = "Neck",
	shoulderR = "ShoulderR",
	shoulderL = "ShoulderL",
	hipR = "HipR",
	hipL = "HipL",
	tail = "TailRoot",
}

-- Where the kit's pieces turn about, in its own space. The kit's own arm and leg are the
-- ones at -X, which the rig has always called the right-hand ones.
local NECK = Vector3.new(0, 2.3, 0)
local SHOULDER = Vector3.new(-0.74, 2.02, 0)
local HIP = Vector3.new(-0.36, 0.96, 0)
local TAIL = Vector3.new(0, 1.2, 0.5)
local WAIST = Vector3.new(0, 1.55, 0)
local RUMP = 0.73 -- the bottom of the body: what rests on a chair
local SKULL = 4.27 -- the top of the head, not counting ears
local EYES = 3.34
local HEAD_WIDTH = 2.6

local HAT_PER_STUD = 1.7 / 3.25 -- how much bigger a hat is made, per stud of head width
local ARM_ON_TABLE = math.rad(78) -- a seated animal's arms reach forward to the table
local LEGS_SITTING = math.rad(84)
local ROOT_SIZE = Vector3.new(1.6, 2, 1.2) -- about the body: what bumps into things

local BLUSH = Color3.fromRGB(240, 150, 150)
local FRONT, BACK = Enum.NormalId.Front, Enum.NormalId.Back

local KIT_NAME = { cat = "Cat", fox = "Fox", bunny = "Bunny", bear = "Bear" }

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)

-- Markings take their colour from the fur they are on: a mask is paler, the rest darker.
local function markingOn(fur: Color3, pattern: string): Color3
	return if pattern == "mask" then fur:Lerp(WHITE, 0.72) else fur:Lerp(BLACK, 0.32)
end

-- The look of what a player wears: the character they chose, changed by each layer they
-- have on (Catalog.LAYERS). `wearing` is item ids by kind, as in a profile.
function Animal.lookFor(wearing: { [string]: string }): Look
	local look = table.clone(Presets.of(wearing[Catalog.CHARACTER]))
	local function worn(kind: string): Types.Item?
		local id = wearing[kind]
		local item = if id then Catalog.item(id) else nil
		return if item and item.kind == kind then item else nil
	end
	local fur, pattern = worn(Catalog.FUR), worn(Catalog.PATTERN)
	if fur and fur.color then
		look.fur = fur.color
	end
	if pattern and pattern.picture then
		look.pattern = pattern.picture
	end
	if look.pattern and (fur or pattern) then
		look.patternColor = markingOn(look.fur, look.pattern)
	end
	local eyes, mouth = worn(Catalog.EYES), worn(Catalog.MOUTH)
	if eyes and eyes.picture then
		look.eyes = eyes.picture
	end
	if mouth and mouth.picture then
		look.mouth = mouth.picture
	end
	local top = worn(Catalog.TOP)
	if top and top.color then
		look.top, look.sleeves = top.color, true
	elseif top then -- bare fur
		look.top, look.sleeves, look.print = nil, false, nil
	end
	local neck = worn(Catalog.NECK)
	if neck and neck.picture then
		look.neck, look.neckColor = neck.picture, neck.color
	end
	return look
end

-- One string that changes whenever the look of what is worn does: for telling whether an
-- animal already built still matches.
function Animal.signature(wearing: { [string]: string }): string
	local parts = { wearing[Catalog.CHARACTER] or Presets.DEFAULT }
	for _, kind in ipairs(Catalog.LAYERS) do
		table.insert(parts, wearing[kind] or "")
	end
	return table.concat(parts, "/")
end

local function kit(): Model
	local found = ReplicatedStorage:FindFirstChild(Animal.KIT)
	assert(found and found:IsA("Model"), "the character kit is missing from ReplicatedStorage")
	return found
end

local function mirrored(v: Vector3): Vector3
	return Vector3.new(-v.X, v.Y, v.Z)
end

-- One piece of the kit, in its place. `otherSide` puts the kit's arm or leg on the +X side.
local function piece(
	model: Model,
	source: string,
	name: string,
	color: Color3,
	group: string,
	otherSide: boolean?
): MeshPart
	local original = kit():FindFirstChild(source)
	assert(original and original:IsA("MeshPart"), "the character kit has no " .. source)
	local part = original:Clone()
	part.Name = name
	part.Color = color
	if otherSide then
		part.CFrame = part.CFrame.Rotation + mirrored(part.Position)
	end
	part:SetAttribute("Group", group)
	part.Parent = model
	return part
end

-- Lays a picture over one face of a piece. Higher layers are drawn over lower ones.
local function paint(
	part: BasePart,
	name: string,
	picture: string?,
	face: Enum.NormalId,
	color: Color3?,
	layer: number
): Decal?
	if not picture then
		return nil
	end
	local decal = Instance.new("Decal")
	decal.Name = name
	decal.Texture = picture
	decal.Face = face
	decal.Color3 = color or Color3.new(1, 1, 1)
	decal.ZIndex = layer
	decal.Parent = part
	return decal
end

local function about(pivot: Vector3, angle: number): CFrame
	return CFrame.new(pivot) * CFrame.Angles(angle, 0, 0) * CFrame.new(-pivot)
end

-- An anchored animal standing at the origin, at the kit's own size.
local function assemble(look: Look): Model
	local model = Instance.new("Model")
	model.Name = "Animal"
	local species = KIT_NAME[look.species] or KIT_NAME.cat
	local fur = look.fur

	local torso = piece(model, "Torso", "Torso", look.top or fur, "body")
	piece(model, "TorsoBack", "TorsoBack", look.top or fur, "body")
	if not look.top then
		paint(torso, "Belly", if look.belly then Pictures.belly else nil, FRONT, look.belly, 1)
	end
	paint(torso, "Print", look.print and Pictures.print[look.print], FRONT, look.printColor, 2)
	paint(torso, "Neck", look.neck and Pictures.neck[look.neck], FRONT, look.neckColor, 3)

	local head = piece(model, "Head", "Head", fur, "head")
	local headBack = piece(model, "HeadBack", "HeadBack", fur, "head")
	paint(head, "Pattern", look.pattern and Pictures.pattern[look.pattern], FRONT, look.patternColor, 1)
	paint(headBack, "Pattern", look.pattern and Pictures.patternBack[look.pattern], BACK, look.patternColor, 1)
	paint(head, "Blush", if look.blush then Pictures.blush else nil, FRONT, BLUSH, 2)
	paint(head, "Mouth", Pictures.mouth[look.mouth] or Pictures.mouth.smile, FRONT, Presets.INK, 3)
	paint(head, "Eyes", Pictures.eyes[look.eyes] or Pictures.eyes.round, FRONT, nil, 4)
	-- shut eyes, shown instead of the open ones for a blink
	local lids = paint(head, "Lids", Pictures.eyes.happy, FRONT, nil, 4)
	if lids then
		lids.Transparency = 1
	end

	local ears = piece(model, "Ears" .. species, "Ears", fur, "head")
	piece(model, "Ears" .. species .. "Back", "EarsBack", fur, "head")
	paint(ears, "Lining", Pictures.ears[look.species] or Pictures.ears.cat, FRONT, look.ears, 1)

	local sleeve = if look.top and look.sleeves then look.top else fur
	piece(model, "Arm", "ArmR", sleeve, "armR")
	piece(model, "Arm", "ArmL", sleeve, "armL", true)
	piece(model, "Leg", "LegR", look.bottoms or fur, "body")
	piece(model, "Leg", "LegL", look.bottoms or fur, "body", true)
	piece(model, "Tail" .. species, "Tail", fur, "body")

	model.PrimaryPart = torso
	return model
end

-- Says where the model's pivot is (a point in the kit's space) and writes down, from
-- there, what whoever poses or dresses this animal needs to know. Then sizes it.
local function finish(model: Model, pivot: Vector3, scale: number)
	local torso = model.PrimaryPart :: BasePart
	torso.PivotOffset = torso.CFrame:ToObjectSpace(CFrame.new(pivot))
	model:ScaleTo(scale)
	model:SetAttribute("Neck", (NECK - pivot) * scale)
	model:SetAttribute("ShoulderR", (SHOULDER - pivot) * scale)
	model:SetAttribute("ShoulderL", (mirrored(SHOULDER) - pivot) * scale)
	model:SetAttribute("EyeHeight", (EYES - pivot.Y) * scale)
	model:SetAttribute("Crown", (SKULL - pivot.Y) * scale)
	model:SetAttribute("HatScale", HAT_PER_STUD * HEAD_WIDTH * scale)
end

local function part(model: Model, name: string): BasePart
	return model:FindFirstChild(name) :: BasePart
end

-- An anchored animal standing on its pivot, as big as one that walks.
function Animal.stand(look: Look): Model
	local model = assemble(look)
	finish(model, Vector3.zero, Animal.WALK_SCALE)
	return model
end

-- An anchored animal sitting on its pivot with its arms out to a table, as the client's
-- AnimalRig expects to find one.
function Animal.seat(look: Look): Model
	local model = assemble(look)
	for _, side in ipairs({ "R", "L" }) do
		local shoulder = if side == "R" then SHOULDER else mirrored(SHOULDER)
		local hip = if side == "R" then HIP else mirrored(HIP)
		local arm, leg = part(model, "Arm" .. side), part(model, "Leg" .. side)
		arm.CFrame = about(shoulder, ARM_ON_TABLE) * arm.CFrame
		leg.CFrame = about(hip, LEGS_SITTING) * leg.CFrame
	end
	finish(model, Vector3.new(0, RUMP, 0), Animal.SEAT_SCALE)
	return model
end

local function joint(name: string, from: BasePart, to: BasePart, pivot: Vector3)
	local at = CFrame.new(pivot)
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = from
	motor.Part1 = to
	motor.C0 = from.CFrame:ToObjectSpace(at)
	motor.C1 = to.CFrame:ToObjectSpace(at)
	motor.Parent = from
end

-- An animal to walk about as: jointed, with a Humanoid, ready to be a player's Character
-- once it has been named and placed. Its Humanoid carries it; the client's Walkers swings
-- its limbs.
function Animal.walker(look: Look): Model
	local scale = Animal.WALK_SCALE
	local model = Animal.stand(look)
	local torso, head = part(model, "Torso"), part(model, "Head")

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = ROOT_SIZE * scale
	root.CFrame = CFrame.new(WAIST * scale)
	root.Transparency = 1
	root.CanQuery = false -- (it is the one part that collides: it keeps the animal out of walls)
	root.Parent = model

	for _, item in ipairs(model:GetChildren()) do
		if item:IsA("BasePart") and item ~= root then
			item.Massless = true
		end
	end

	local names = Animal.JOINTS
	joint(names.waist, root, torso, WAIST * scale)
	joint(names.neck, torso, head, NECK * scale)
	joint(names.shoulderR, torso, part(model, "ArmR"), SHOULDER * scale)
	joint(names.shoulderL, torso, part(model, "ArmL"), mirrored(SHOULDER) * scale)
	joint(names.hipR, torso, part(model, "LegR"), HIP * scale)
	joint(names.hipL, torso, part(model, "LegL"), mirrored(HIP) * scale)
	joint(names.tail, torso, part(model, "Tail"), TAIL * scale)
	-- everything else rides on the part it belongs to
	local riders: { [string]: BasePart } = { TorsoBack = torso, HeadBack = head, Ears = head, EarsBack = head }
	for name, on in riders do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = on
		weld.Part1 = part(model, name)
		weld.Parent = on
	end

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = (WAIST.Y - ROOT_SIZE.Y / 2) * scale
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.AutomaticScalingEnabled = false
	humanoid.WalkSpeed = 14
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = 5
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model

	for _, item in ipairs(model:GetChildren()) do
		if item:IsA("BasePart") then
			item.Anchored = false
		end
	end
	model.PrimaryPart = root
	CollectionService:AddTag(model, Animal.WALKER_TAG)
	return model
end

return Animal
