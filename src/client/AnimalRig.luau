--!strict
--[[
	AnimalRig — moves one of the toy animals.

	Each animal is a handful of anchored meshes tagged with a Group attribute
	("head", "armR", "armL" or "body"). There are no joints: a pose is applied by
	placing every part from its resting spot, so a head can turn, an arm can lift and
	the whole animal can hop or lean.

		local rig = AnimalRig.read(model)
		AnimalRig.apply(rig, { yaw = 0.3, armR = math.rad(58) })
		AnimalRig.blink(rig, true)

	The card tables (Table/Animals) and the wardrobe shop (ShopAnimals) both pose
	their animals through here, so the two never drift apart.
]]

local AnimalRig = {}

AnimalRig.NECK = Vector3.new(0, 2.75, 0) -- the point a head turns about, in the animal's frame
AnimalRig.SHOULDER_RIGHT = Vector3.new(-0.95, 2.3, -0.15) -- the point each arm swings about
AnimalRig.SHOULDER_LEFT = Vector3.new(0.95, 2.3, -0.15)
AnimalRig.EYE_HEIGHT = 4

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
	eyes: Piece?,
	glints: BasePart?,
}

-- Learns where an animal's parts rest. Nil if the model is not an animal that can be posed.
function AnimalRig.read(model: Model): Rig?
	if not model.PrimaryPart then
		return nil
	end
	local rest = model:GetPivot()
	local rig: Rig = { model = model, rest = rest, pieces = {}, eyes = nil, glints = nil }
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("BasePart") then
			local piece: Piece = {
				part = child,
				group = (child:GetAttribute("Group") :: string?) or "body",
				rel = rest:ToObjectSpace(child.CFrame),
				size = child.Size,
			}
			table.insert(rig.pieces, piece)
			if child.Name == "Eyes" then
				rig.eyes = piece
			elseif child.Name == "Glints" then
				rig.glints = child
			end
		end
	end
	return rig
end

local function swing(body: CFrame, shoulder: Vector3, angle: number): CFrame
	return body * CFrame.new(shoulder) * CFrame.Angles(angle, 0, 0) * CFrame.new(-shoulder)
end

function AnimalRig.apply(rig: Rig, pose: Pose)
	local neck = AnimalRig.NECK
	local body = rig.rest
		* CFrame.Angles(0, pose.turn or 0, 0)
		* CFrame.new(0, pose.lift or 0, 0)
		* CFrame.Angles(-(pose.lean or 0), 0, pose.sway or 0)
	local head = body
		* CFrame.new(neck + Vector3.new(0, pose.nod or 0, 0))
		* CFrame.Angles(0, pose.yaw or 0, 0)
		* CFrame.Angles(pose.pitch or 0, 0, pose.tilt or 0)
		* CFrame.new(-neck)
	local armR = swing(body, AnimalRig.SHOULDER_RIGHT, pose.armR or 0)
	local armL = swing(body, AnimalRig.SHOULDER_LEFT, pose.armL or 0)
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
	local eyes = rig.eyes
	if eyes then
		eyes.part.Size = if shut then eyes.size * Vector3.new(1, 0.1, 1) else eyes.size
	end
	local glints = rig.glints
	if glints then
		glints.Transparency = if shut then 1 else 0
	end
end

return AnimalRig
