--!strict
--[[
	Hats — small hats built from a few parts and welded to the head.
]]

local Common = require(script.Parent.Common)

local Hats = {}

local HAT_NAME = Common.HAT_NAME

type Piece = {
	shape: Enum.PartType,
	size: Vector3,
	at: CFrame, -- from the top of the head
	color: Color3,
	material: Enum.Material?,
}

local GOLD = Color3.fromRGB(226, 184, 84)
local INK = Color3.fromRGB(24, 22, 26)
local UP = CFrame.Angles(0, 0, math.pi / 2) -- stands a cylinder on its end

local function disc(diameter: number, height: number, y: number, color: Color3, material: Enum.Material?): Piece
	return {
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(height, diameter, diameter),
		at = CFrame.new(0, y, 0) * UP,
		color = color,
		material = material,
	}
end

local function crownPoints(): { Piece }
	local pieces: { Piece } = { disc(1.3, 0.35, 0.12, GOLD, Enum.Material.Metal) }
	for i = 1, 6 do
		local turn = CFrame.Angles(0, i * math.pi / 3, 0)
		table.insert(pieces, {
			shape = Enum.PartType.Block,
			size = Vector3.new(0.26, 0.5, 0.12),
			at = turn * CFrame.new(0, 0.5, 0.58),
			color = GOLD,
			material = Enum.Material.Metal,
		})
		table.insert(pieces, {
			shape = Enum.PartType.Ball,
			size = Vector3.one * 0.2,
			at = turn * CFrame.new(0, 0.82, 0.58),
			color = if i % 2 == 0 then Color3.fromRGB(190, 40, 60) else Color3.fromRGB(60, 150, 190),
			material = Enum.Material.Neon,
		})
	end
	return pieces
end

local HATS: { [string]: { Piece } } = {
	party = {
		disc(1.0, 0.3, 0.1, Color3.fromRGB(58, 150, 150)),
		disc(0.76, 0.3, 0.4, Color3.fromRGB(236, 226, 204)),
		disc(0.52, 0.3, 0.7, Color3.fromRGB(214, 110, 44)),
		disc(0.28, 0.3, 1.0, Color3.fromRGB(58, 150, 150)),
		{ shape = Enum.PartType.Ball, size = Vector3.one * 0.3, at = CFrame.new(0, 1.25, 0), color = GOLD },
	},
	tophat = {
		disc(1.9, 0.1, 0.02, INK),
		disc(1.2, 1.2, 0.65, INK),
		disc(1.24, 0.22, 0.2, Color3.fromRGB(132, 30, 42)),
	},
	dealer = {
		disc(1.34, 0.26, 0.0, Color3.fromRGB(30, 62, 62)),
		{
			shape = Enum.PartType.Block,
			size = Vector3.new(1.3, 0.06, 0.8),
			at = CFrame.new(0, -0.1, -0.85) * CFrame.Angles(math.rad(-12), 0, 0),
			color = Color3.fromRGB(46, 140, 110),
			material = Enum.Material.Glass,
		},
	},
	crown = crownPoints(),
}

-- An animal's head is far bigger than the hats were first drawn for. Whoever builds an
-- animal (shared Animal) writes on it how much bigger a hat must be made ("HatScale")
-- and, for one that sits, how far above its pivot the top of its skull is ("Crown").
local function numberOn(model: Model, name: string, otherwise: number): number
	local value = model:GetAttribute(name)
	return if typeof(value) == "number" then value else otherwise
end

-- How far the named hat reaches above the top of the head, before it is scaled (0 for
-- none). A cylinder stood on its end is as tall as its length.
function Hats.height(id: string?): number
	local pieces = id and HATS[id]
	if not pieces then
		return 0
	end
	local top = 0
	for _, piece in pieces do
		local tall = if piece.shape == Enum.PartType.Cylinder then piece.size.X else piece.size.Y
		top = math.max(top, piece.at.Position.Y + tall / 2)
	end
	return top
end

-- Builds the named hat with the bottom of its brim at `crown`. `fixedTo` is the head it is
-- welded to; without one the hat is anchored where it is built (for a picture of it, or
-- on a toy animal, whose parts are placed rather than jointed). `scale` makes it bigger.
function Hats.build(id: string, crown: CFrame, fixedTo: BasePart?, scale: number?): Model?
	local pieces = HATS[id]
	if not pieces then
		return nil
	end
	local by = scale or 1
	local hat = Instance.new("Model")
	hat.Name = HAT_NAME
	for _, piece in ipairs(pieces) do
		local part = Instance.new("Part")
		part.Name = "HatPiece"
		part.Shape = piece.shape
		part.Size = piece.size * by
		part.CFrame = crown * (piece.at.Rotation + piece.at.Position * by)
		part.Color = piece.color
		part.Material = piece.material or Enum.Material.SmoothPlastic
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part.Anchored = if fixedTo then fixedTo.Anchored else true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = hat
		if fixedTo then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = fixedTo
			weld.Part1 = part
			weld.Parent = part
		end
	end
	return hat
end

-- Puts the named hat on the character's head; nil (or an unknown name) takes it off.
function Hats.set(character: Model, id: string?)
	Common.remove(character, HAT_NAME)
	local head = character:FindFirstChild("Head")
	if not id or not head or not head:IsA("BasePart") then
		return
	end
	local hat =
		Hats.build(id, head.CFrame * CFrame.new(0, head.Size.Y / 2, 0), head, numberOn(character, "HatScale", 1))
	if hat then
		hat.Parent = character
	end
end

-- The same for a toy animal a player sits as. The hat is marked as part of the head, so
-- whatever poses the animal (the client's AnimalRig) turns and nods it with the head.
function Hats.setOnAnimal(animal: Model, id: string?)
	Common.remove(animal, HAT_NAME)
	if not id then
		return
	end
	local crown = animal:GetPivot() * CFrame.new(0, numberOn(animal, "Crown", 5.2), 0)
	local hat = Hats.build(id, crown, nil, numberOn(animal, "HatScale", 1.7))
	if hat then
		hat:SetAttribute("Group", "head")
		hat.Parent = animal
	end
end

return Hats
