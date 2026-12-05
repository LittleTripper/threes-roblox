--!strict
--[[
	Animal — builds an animal from the character kit: the one you walk about as, the one
	that sits at a card table, and the still ones the shop shows.

	The kit (ReplicatedStorage.ThreesCharacterKit, modelled in Blender: see
	art/blender_character_kit.py) is one body standing at the origin, feet on the ground,
	facing -Z: a head on a neck, a torso, an upper arm and a forearm with its paw, a
	thigh and a shin with its foot, and for each species its ears and tail. Skeleton says
	where every joint is. Every piece takes a colour, and pictures (Animal/Pictures) are
	painted on the head and torso as Decals.

	A Decal shows on every triangle of its part, front and back alike, so the painted
	pieces (head, torso) each come as two parts: the front half, which keeps the plain
	name and carries the face or the print, and a "Back" half.

		local figure = Animal.seat(Animal.Presets.of("rusty")) -- anchored, for a chair
		local character, body = Animal.walker(look) -- to walk about as

	A seated animal is posed by the client's AnimalRig, which reads the Group on each
	part and the joints written on the model. A walker is moved by its Humanoid and
	animated by the client's Walkers through the Motor6Ds named in JOINTS.

	A walker is two models. Roblox draws the parts of a model holding a Humanoid as one
	merged character and folds their Decals into a small shared texture, and on our heads
	the face drops out altogether. So the Character is only what walks: the
	HumanoidRootPart, which collides, and the Humanoid. The animal you see is its Body, a
	model of its own kept beside it in the world and joined to that root, so it moves
	with it. Animal.bodyOf finds the body a character carries.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(script.Parent.Catalog)
local Types = require(script.Parent.Types)
local Pictures = require(script.Pictures)
local Presets = require(script.Presets)
local Skeleton = require(script.Skeleton)

type Look = Types.AnimalLook

local Animal = {}

Animal.Presets = Presets
Animal.Pictures = Pictures
Animal.KIT = "ThreesCharacterKit"
Animal.WALKER_TAG = "ThreesWalker" -- on every character that walks, for the client to animate
Animal.BODY = "Body" -- ObjectValue in a walking character: the animal model it carries
Animal.WALK_SCALE = 1.3 -- about as tall as a Roblox avatar
Animal.SEAT_SCALE = 1.5 -- a little bigger in a chair, to sit well at a card table
-- How far below a walker's root the bottom of its torso is: what rests on a seat.
Animal.SEAT_BELOW_ROOT = (Skeleton.waist.Y - Skeleton.rump) * Animal.WALK_SCALE

-- The names of a walker's joints (Motor6Ds), each under the part it hangs from.
Animal.JOINTS = {
	waist = "Waist",
	neck = "Neck",
	shoulderR = "ShoulderR",
	shoulderL = "ShoulderL",
	elbowR = "ElbowR",
	elbowL = "ElbowL",
	hipR = "HipR",
	hipL = "HipL",
	kneeR = "KneeR",
	kneeL = "KneeL",
	tail = "TailRoot",
	tailTip = "TailBend",
}

-- Where the kit's pieces turn about, in its own space (see Skeleton). The arm and leg
-- in the kit are the R ones, at -X, the side the table's rig has always called right.
local NECK = Skeleton.neck
local WAIST = Skeleton.waist
local SHOULDER, ELBOW = Skeleton.shoulderR, Skeleton.elbowR
local HIP, KNEE = Skeleton.hipR, Skeleton.kneeR
local TAIL_ROOT = Skeleton.tailRoot
local TAIL_BEND: { [string]: Vector3 } = { cat = Skeleton.tailMidCat, fox = Skeleton.tailMidFox }

local HAT_PER_STUD = 1.7 / 3.25 -- how much bigger a hat is made, per stud of head width
local ARM_ON_TABLE = math.rad(62) -- a seated animal's arms reach forward to the table
local ELBOW_ON_TABLE = math.rad(38) -- and bend at the elbow, paws on the cloth
local SIT = math.rad(88) -- thighs forward on the chair, shins hanging straight down
local ROOT_SIZE = Vector3.new(1.6, 2, 1.2) -- about the body: what bumps into things
local TAIL_TIP_PALER = 0.7 -- a fox's tail ends in a pale tip

local BLUSH = Color3.fromRGB(240, 150, 150)
local TOWARD_FRONT, TOWARD_BACK = Vector3.new(0, 0, -1), Vector3.new(0, 0, 1) -- in the kit, which faces -Z

local KIT_NAME = { cat = "Cat", fox = "Fox", bunny = "Bunny", bear = "Bear" }
local NECKWEAR: { [string]: string } = { scarf = "Scarf", bowtie = "Bowtie" } -- look.neck -> kit piece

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

-- Which face of a part looks toward `direction` (in the kit, before the animal is moved).
-- The kit's parts may have come out of the importer turned round inside, so a picture
-- for the front of the head is not always on the part's Front face.
local function faceToward(part: BasePart, direction: Vector3): Enum.NormalId
	local v = part.CFrame:VectorToObjectSpace(direction)
	local ax, ay, az = math.abs(v.X), math.abs(v.Y), math.abs(v.Z)
	if az >= ax and az >= ay then
		return if v.Z < 0 then Enum.NormalId.Front else Enum.NormalId.Back
	elseif ax >= ay then
		return if v.X > 0 then Enum.NormalId.Right else Enum.NormalId.Left
	end
	return if v.Y > 0 then Enum.NormalId.Top else Enum.NormalId.Bottom
end

-- Lays a picture over the side of a piece that looks toward `direction`. Higher layers
-- are drawn over lower ones.
local function paint(
	part: BasePart,
	name: string,
	picture: string?,
	direction: Vector3,
	color: Color3?,
	layer: number
): Decal?
	if not picture then
		return nil
	end
	local decal = Instance.new("Decal")
	decal.Name = name
	decal.Texture = picture
	decal.Face = faceToward(part, direction)
	decal.Color3 = color or Color3.new(1, 1, 1)
	decal.ZIndex = layer
	decal.Parent = part
	return decal
end

-- A turn of `angle` about the line through `pivot` from side to side (forward is positive).
local function about(pivot: Vector3, angle: number): CFrame
	return CFrame.new(pivot) * CFrame.Angles(angle, 0, 0) * CFrame.new(-pivot)
end

local function sideOf(v: Vector3, side: string): Vector3
	return if side == "R" then v else Vector3.new(-v.X, v.Y, v.Z)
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
		paint(torso, "Belly", if look.belly then Pictures.belly else nil, TOWARD_FRONT, look.belly, 1)
	end
	paint(torso, "Print", look.print and Pictures.print[look.print], TOWARD_FRONT, look.printColor, 2)
	piece(model, "Neck", "Neck", fur, "body")
	if look.neck then
		local wear = NECKWEAR[look.neck]
		if wear then
			piece(model, wear, "Neckwear", look.neckColor or fur, "body")
		end
	end

	local head = piece(model, "Head", "Head", fur, "head")
	local headBack = piece(model, "HeadBack", "HeadBack", fur, "head")
	paint(head, "Pattern", look.pattern and Pictures.pattern[look.pattern], TOWARD_FRONT, look.patternColor, 1)
	paint(headBack, "Pattern", look.pattern and Pictures.patternBack[look.pattern], TOWARD_BACK, look.patternColor, 1)
	paint(head, "Blush", if look.blush then Pictures.blush else nil, TOWARD_FRONT, BLUSH, 2)
	paint(head, "Mouth", Pictures.mouth[look.mouth] or Pictures.mouth.smile, TOWARD_FRONT, Presets.INK, 3)
	paint(head, "Eyes", Pictures.eyes[look.eyes] or Pictures.eyes.round, TOWARD_FRONT, nil, 4)
	-- shut eyes, shown instead of the open ones for a blink
	local lids = paint(head, "Lids", Pictures.eyes.happy, TOWARD_FRONT, nil, 4)
	if lids then
		lids.Transparency = 1
	end
	piece(model, "Ears" .. species, "Ears", fur, "head")
	piece(model, "EarsInner" .. species, "EarsInner", look.ears, "head")

	-- sleeves on the upper arms; forearms and paws are fur
	local sleeve = if look.top and look.sleeves then look.top else fur
	for _, side in ipairs({ "R", "L" }) do
		local other = side == "L"
		local arm = if side == "R" then "armR" else "armL"
		piece(model, "UpperArm", "UpperArm" .. side, sleeve, arm, other)
		piece(model, "Forearm", "Forearm" .. side, fur, arm, other)
		piece(model, "Thigh", "Thigh" .. side, look.bottoms or fur, "body", other)
		piece(model, "Shin", "Shin" .. side, fur, "body", other)
	end
	piece(model, "Tail" .. species, "Tail", fur, "body")
	if TAIL_BEND[look.species] then
		local tip = if look.species == "fox" then fur:Lerp(WHITE, TAIL_TIP_PALER) else fur
		piece(model, "Tail" .. species .. "Tip", "TailTip", tip, "body")
	end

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
	model:SetAttribute("EyeHeight", (Skeleton.eyes - pivot.Y) * scale)
	model:SetAttribute("Crown", (Skeleton.crown - pivot.Y) * scale)
	model:SetAttribute("HatScale", HAT_PER_STUD * Skeleton.headWidth * scale)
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
		local shoulder, elbow = sideOf(SHOULDER, side), sideOf(ELBOW, side)
		local hip, knee = sideOf(HIP, side), sideOf(KNEE, side)
		local upper, fore = part(model, "UpperArm" .. side), part(model, "Forearm" .. side)
		local thigh, shin = part(model, "Thigh" .. side), part(model, "Shin" .. side)
		-- the inner joint first, then the whole limb about the outer one
		fore.CFrame = about(shoulder, ARM_ON_TABLE) * about(elbow, ELBOW_ON_TABLE) * fore.CFrame
		upper.CFrame = about(shoulder, ARM_ON_TABLE) * upper.CFrame
		shin.CFrame = about(hip, SIT) * about(knee, -SIT) * shin.CFrame
		thigh.CFrame = about(hip, SIT) * thigh.CFrame
	end
	finish(model, Vector3.new(0, Skeleton.rump, 0), Animal.SEAT_SCALE)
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
	motor.Parent = to -- as in Roblox's own rigs: a joint lives in the part it moves
end

-- The animal a walking character carries, or nil while it has none (on a client, also
-- while its body has not streamed in).
function Animal.bodyOf(character: Model): Model?
	local link = character:FindFirstChild(Animal.BODY)
	local body = if link and link:IsA("ObjectValue") then link.Value else nil
	return if body and body:IsA("Model") then body else nil
end

-- Puts a walking character at `at` with its body, in the world or not yet.
function Animal.pivotWalker(character: Model, at: CFrame)
	local body = Animal.bodyOf(character)
	local from = character:GetPivot()
	character:PivotTo(at)
	if body then
		body:PivotTo(at * from:ToObjectSpace(body:GetPivot()))
	end
end

-- An animal to walk about as: a Character (HumanoidRootPart and Humanoid) to be named,
-- placed (pivotWalker) and given to a player, and the Body it carries, which goes in the
-- world beside it. The Humanoid carries both; the client's Walkers swings the limbs.
function Animal.walker(look: Look): (Model, Model)
	local scale = Animal.WALK_SCALE
	local body = Animal.stand(look)
	body.Name = "Body"
	body.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- all its joints arrive together
	local torso, head = part(body, "Torso"), part(body, "Head")
	for _, item in ipairs(body:GetChildren()) do
		if item:IsA("BasePart") then
			item.Massless = true
		end
	end

	local character = Instance.new("Model")
	character.Name = "Animal"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = ROOT_SIZE * scale
	root.CFrame = CFrame.new(WAIST * scale)
	root.Transparency = 1
	root.CanQuery = false -- (it is the one part that collides: it keeps the animal out of walls)
	root.Parent = character

	local names = Animal.JOINTS :: { [string]: string }
	joint(names.waist, root, torso, WAIST * scale)
	joint(names.neck, torso, head, NECK * scale)
	for _, side in ipairs({ "R", "L" }) do
		local upper, fore = part(body, "UpperArm" .. side), part(body, "Forearm" .. side)
		local thigh, shin = part(body, "Thigh" .. side), part(body, "Shin" .. side)
		joint(names["shoulder" .. side], torso, upper, sideOf(SHOULDER, side) * scale)
		joint(names["elbow" .. side], upper, fore, sideOf(ELBOW, side) * scale)
		joint(names["hip" .. side], torso, thigh, sideOf(HIP, side) * scale)
		joint(names["knee" .. side], thigh, shin, sideOf(KNEE, side) * scale)
	end
	local tail = part(body, "Tail")
	joint(names.tail, torso, tail, TAIL_ROOT * scale)
	local tip = body:FindFirstChild("TailTip")
	local bend = TAIL_BEND[look.species]
	if tip and tip:IsA("BasePart") and bend then
		joint(names.tailTip, tail, tip, bend * scale)
	end
	-- everything else rides on the part it belongs to
	local riders: { [string]: BasePart } = {
		TorsoBack = torso,
		Neck = torso,
		Neckwear = torso,
		HeadBack = head,
		Ears = head,
		EarsInner = head,
	}
	for name, on in riders do
		local rider = body:FindFirstChild(name)
		if rider and rider:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = on
			weld.Part1 = rider
			weld.Parent = on
		end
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
	humanoid.Parent = character

	local link = Instance.new("ObjectValue")
	link.Name = Animal.BODY
	link.Value = body
	link.Parent = character

	root.Anchored = false
	for _, item in ipairs(body:GetChildren()) do
		if item:IsA("BasePart") then
			item.Anchored = false
		end
	end
	character.PrimaryPart = root
	CollectionService:AddTag(character, Animal.WALKER_TAG)
	return character, body
end

return Animal
