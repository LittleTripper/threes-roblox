--!strict
--[[
	ImportCharacterKit — sets an imported copy of the character kit straight and makes
	it the game's kit. Edit time only.

	The kit is modelled by art/blender_character_kit.py and written out by
	art/character_kit.py, uploaded, and inserted into the place. The importer puts the
	pieces wherever it likes and may turn the whole model round, so this puts each part
	where Skeleton.centres says it belongs (feet on the ground at the origin, facing -Z)
	and checks every one landed there:

		local import = require(game.ServerStorage.ImportCharacterKit)
		import(game.ServerStorage.ThreesCharacterKitImport) -- -> report

	The kit replaces ReplicatedStorage.ThreesCharacterKit, and the import is destroyed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KIT = "ThreesCharacterKit"
local SIZE_TOLERANCE = 0.02 -- studs a part's size may differ from the model's

type Measures = {
	centres: { [string]: Vector3 },
	sizes: { [string]: Vector3 },
}

-- Studio keeps a required module for the whole session, and art/character_kit.py rewrites
-- Skeleton while Studio is open, so each run requires a fresh copy of it.
local function freshSkeleton(): Measures
	local source = ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Animal"):WaitForChild("Skeleton")
	local copy = source:Clone()
	copy.Name = "SkeletonReading"
	copy.Parent = source.Parent
	local ok, result = pcall(require, copy)
	copy:Destroy()
	assert(ok, result)
	return result :: Measures
end

local function partsOf(model: Model): { [string]: MeshPart }
	local found: { [string]: MeshPart } = {}
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("MeshPart") then
			found[item.Name] = item
		end
	end
	return found
end

return function(import: Model): string
	local parts = partsOf(import)
	local head, back = parts.Head, parts.HeadBack
	assert(head and back, "the import has no Head and HeadBack")

	-- Which way the import faces, from where the face is: the front half of the head is
	-- further forward than its back half.
	local frame = head.CFrame.Rotation
	local towardBack = frame:VectorToObjectSpace(back.Position - head.Position)
	local turn = if towardBack.Z < 0 then CFrame.Angles(0, math.pi, 0) else CFrame.identity

	local kit = Instance.new("Model")
	kit.Name = KIT
	local worst, worstName, missing = 0, "", {}
	local skeleton = freshSkeleton()
	local centres, sizes = skeleton.centres, skeleton.sizes
	for name, wanted in centres do
		local part = parts[name]
		if not part then
			table.insert(missing, name)
			continue
		end
		local copy = part:Clone()
		local turned = turn * frame:ToObjectSpace(part.CFrame.Rotation)
		copy.CFrame = CFrame.new(wanted) * turned
		copy.Anchored = true
		copy.CanCollide = false
		copy.CanTouch = false
		copy.CanQuery = false
		copy.Material = Enum.Material.SmoothPlastic
		copy.CollisionFidelity = Enum.CollisionFidelity.Box
		copy.Parent = kit
		-- a part whose size differs from the model's has been squashed or stretched
		local size = sizes[name]
		local gap = if size then copy.Size - size else Vector3.zero
		local off = math.max(math.abs(gap.X), math.abs(gap.Y), math.abs(gap.Z))
		if off > worst then
			worst, worstName = off, name
		end
	end

	-- the halves of each painted piece must still meet: their boxes are the same box
	local function sameBox(a: string, b: string): number
		local pa, pb = kit:FindFirstChild(a) :: BasePart?, kit:FindFirstChild(b) :: BasePart?
		if not (pa and pb) then
			return math.huge
		end
		local spanA, spanB = pa.Size, pb.Size
		return math.abs(spanA.X - spanB.X) + math.abs(spanA.Y - spanB.Y)
	end
	local headMismatch, torsoMismatch = sameBox("Head", "HeadBack"), sameBox("Torso", "TorsoBack")

	local old = ReplicatedStorage:FindFirstChild(KIT)
	if old then
		old:Destroy()
	end
	kit.Parent = ReplicatedStorage
	import:Destroy()

	return string.format(
		"%d pieces, %d missing (%s); turned %s; largest size change %.3f (%s); halves differ by %.3f / %.3f",
		#kit:GetChildren(),
		#missing,
		table.concat(missing, ", "),
		if turn == CFrame.identity then "no" else "half round",
		worst,
		worstName,
		headMismatch,
		torsoMismatch
	) .. (if worst > SIZE_TOLERANCE then " -- CHECK SIZES" else "")
end
