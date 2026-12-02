--!strict
--[[
	AnimalRig — moves one of the toy animals.

	Each animal is a handful of anchored meshes tagged with a Group attribute
	("head", "armR", "armL" or "body"). There are no joints: a pose is applied by
	placing every part from its resting spot, so a head can turn, an arm can lift and
	the whole animal can hop or lean. Where the head and arms turn about is written on
	the model by whoever built it (shared Animal.seat).

		local rig = AnimalRig.read(model)
		AnimalRig.apply(rig, { yaw = 0.3, armR = math.rad(58) })
		AnimalRig.blink(rig, true)

	The card tables (Table/Animals) and the wardrobe shop (ShopAnimals) both pose
	their animals through here, so the two never drift apart.
]]

local AnimalRig = {}

-- Used for a model that does not say where its own joints are.
local NECK = Vector3.new(0, 2.75, 0) -- the point a head turns about, in the animal's frame
local SHOULDER_RIGHT = Vector3.new(-0.95, 2.3, -0.15) -- the point each arm swings about
local SHOULDER_LEFT = Vector3.new(0.95, 2.3, -0.15)
local EYE_HEIGHT = 4

-- Every field is optional; one left out is at rest.
export type Pose = {
	turn: number?, -- the whole animal about its own upright, radians
	lift: number?, -- the whole animal off the ground, studs
	lean: number?, -- forward, radians
	sway: number?, -- side to side, radians
	yaw: number?, -- the head: left and right
	pitch: number?, -- up and down
	tilt: number?, -- ear toward shoulder
	nod: number?, -- the head rising and falling on the neck, studs
	armR: number?, -- each arm swung forward and up from the shoulder, radians
	armL: number?,
}

type Piece = { part: BasePart, group: string, rel: CFrame, size: Vector3 }

export type Rig = {
	model: Model,
	rest: CFrame,
	pieces: { Piece },
	neck: Vector3,
	shoulderR: Vector3,
	shoulderL: Vector3,
	eyeHeight: number, -- studs above the pivot
	eyes: Decal?, -- the open eyes and, shown instead for a blink, the shut ones
	lids: Decal?,
}

local function vectorOn(model: Model, name: string, otherwise: Vector3): Vector3
	local value = model:GetAttribute(name)
	return if typeof(value) == "Vector3" then value else otherwise
end

-- Learns where an animal's parts rest. Nil if the model is not an animal that can be posed.
function AnimalRig.read(model: Model): Rig?
	if not model.PrimaryPart then
		return nil
	end
	local rest = model:GetPivot()
	local height = model:GetAttribute("EyeHeight")
	local rig: Rig = {
		model = model,
		rest = rest,
		pieces = {},
		neck = vectorOn(model, "Neck", NECK),
		shoulderR = vectorOn(model, "ShoulderR", SHOULDER_RIGHT),
		shoulderL = vectorOn(model, "ShoulderL", SHOULDER_LEFT),
		eyeHeight = if typeof(height) == "number" then height else EYE_HEIGHT,
		eyes = nil,
		lids = nil,
	}
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			AnimalRig.adopt(rig, part)
		end
	end
	return rig
end

-- Which group a part moves with: its own Group attribute, or that of the model it is in
-- (a hat is one model marked "head").
local function groupOf(part: BasePart, model: Model): string
	local own = part:GetAttribute("Group")
	local parent = part.Parent
	local theirs = if parent and parent ~= model then parent:GetAttribute("Group") else nil
	local group = own or theirs
	return if typeof(group) == "string" then group else "body"
end

-- Takes on one more part of the animal. It must still be where it was built (nothing has
-- posed it yet), which is true of a part that has only just arrived from the server.
function AnimalRig.adopt(rig: Rig, part: BasePart)
	local piece: Piece = {
		part = part,
		group = groupOf(part, rig.model),
		rel = rig.rest:ToObjectSpace(part.CFrame),
		size = part.Size,
	}
	table.insert(rig.pieces, piece)
	if part.Name == "Head" then
		local eyes, lids = part:FindFirstChild("Eyes"), part:FindFirstChild("Lids")
		rig.eyes = if eyes and eyes:IsA("Decal") then eyes else nil
		rig.lids = if lids and lids:IsA("Decal") then lids else nil
	end
end

local function swing(body: CFrame, shoulder: Vector3, angle: number): CFrame
	return body * CFrame.new(shoulder) * CFrame.Angles(angle, 0, 0) * CFrame.new(-shoulder)
end

function AnimalRig.apply(rig: Rig, pose: Pose)
	local neck = rig.neck
	local body = rig.rest
		* CFrame.Angles(0, pose.turn or 0, 0)
		* CFrame.new(0, pose.lift or 0, 0)
		* CFrame.Angles(-(pose.lean or 0), 0, pose.sway or 0)
	local head = body
		* CFrame.new(neck + Vector3.new(0, pose.nod or 0, 0))
		* CFrame.Angles(0, pose.yaw or 0, 0)
		* CFrame.Angles(pose.pitch or 0, 0, pose.tilt or 0)
		* CFrame.new(-neck)
	local armR = swing(body, rig.shoulderR, pose.armR or 0)
	local armL = swing(body, rig.shoulderL, pose.armL or 0)
	for _, piece in ipairs(rig.pieces) do
		local group = piece.group
		local frame = if group == "head"
			then head
			elseif group == "armR" then armR
			elseif group == "armL" then armL
			else body
		piece.part.CFrame = frame * piece.rel
	end
end

-- Shuts or opens the eyes.
function AnimalRig.blink(rig: Rig, shut: boolean)
	local eyes, lids = rig.eyes, rig.lids
	if eyes and lids then
		eyes.Transparency = if shut then 1 else 0
		lids.Transparency = if shut then 0 else 1
	end
end

return AnimalRig
