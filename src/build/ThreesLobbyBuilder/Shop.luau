--!strict
--[[
	Shop — the wardrobe, on the east side of the square.

	A boutique you walk into. The characters you can play as stand on plinths in
	front of a curtain at the back; in the middle is a small round stage where
	the shop shows you (the client stands a copy of your avatar there to try
	things on). The client finds these by name: Stage, Character_<item id>.
]]

local Features = require(script.Parent.Features)
local Fittings = require(script.Parent.Fittings)
local Kit = require(script.Parent.Kit)
local Street = require(script.Parent.Street)

local Shop = {}

local FRONT = 62 -- x of the inside of the front wall
local DEPTH = 42
local HALF_WIDTH = 20
local DOOR_HALF, DOOR_TOP = 6, 10.5
local FACE_HEIGHT = 22
local WOOD = Enum.Material.Wood
local METAL = Enum.Material.Metal
local TEAL = Color3.fromRGB(40, 86, 90)

local function papered(part: Part): Part
	return Kit.texture(part, Enum.Material.Plaster, Kit.WALLPAPER)
end

local function shell(parent: Instance)
	local h = Kit.HEIGHT
	local midY = Kit.FLOOR_Y + h / 2
	local midX = FRONT + DEPTH / 2
	local floor = Kit.block(
		parent,
		"Floor",
		Vector3.new(DEPTH + 4, 1, HALF_WIDTH * 2 + 4),
		Vector3.new(midX, Kit.FLOOR_Y - 0.5, 0),
		Color3.fromRGB(66, 64, 66),
		nil,
		true
	)
	Kit.texture(floor, Enum.Material.WoodPlanks, Kit.PARQUET)
	floor.CastShadow = false
	Kit.block(
		parent,
		"Ceiling",
		Vector3.new(DEPTH + 3.5, 1, HALF_WIDTH * 2 + 4), -- stops short of the shop front
		Vector3.new(midX + 0.25, Kit.FLOOR_Y + h + 0.5, 0),
		Kit.PLASTER,
		Enum.Material.Plaster,
		true
	)
	papered(
		Kit.block(
			parent,
			"Wall",
			Vector3.new(2, h, HALF_WIDTH * 2 + 4),
			Vector3.new(FRONT + DEPTH + 1, midY, 0),
			Kit.PAPER,
			nil,
			true
		)
	)
	for _, sz in { -1, 1 } do
		papered(
			Kit.block(
				parent,
				"Wall",
				Vector3.new(DEPTH, h, 2),
				Vector3.new(midX, midY, sz * (HALF_WIDTH + 1)),
				Kit.PAPER,
				nil,
				true
			)
		)
		local width = HALF_WIDTH - DOOR_HALF
		papered(
			Kit.block(
				parent,
				"Wall",
				Vector3.new(0.6, h, width),
				Vector3.new(FRONT + 0.3, midY, sz * (DOOR_HALF + width / 2)),
				Kit.PAPER,
				nil,
				true
			)
		)
		local sideWall = Kit.wall(Vector3.new(midX, 0, sz * HALF_WIDTH), Vector3.new(0, 0, -sz))
		Fittings.wainscot(
			parent,
			Vector3.new(FRONT + 0.3, 0, sz * HALF_WIDTH), -- its end is buried in the front wall
			Vector3.new(FRONT + DEPTH, 0, sz * HALF_WIDTH),
			Vector3.new(0, 0, -sz),
			TEAL
		)
		Fittings.sconce(parent, sideWall, -7, 9) -- clear of the bookcase
		Fittings.sconce(parent, sideWall, 14, 9)
	end
	papered(
		Kit.block(
			parent,
			"Wall",
			Vector3.new(0.6, h - DOOR_TOP, DOOR_HALF * 2),
			Vector3.new(FRONT + 0.3, Kit.FLOOR_Y + (h + DOOR_TOP) / 2, 0),
			Kit.PAPER
		)
	)
	Features.pendant(parent, Vector3.new(FRONT + 12, Kit.FLOOR_Y + h, 0), 0.9, 34)
	Fittings.rug(parent, Vector3.new(FRONT + 14, 0, 0), 18, Kit.WINE)
end

local function face(parent: Instance)
	local frame = Kit.wall(Vector3.new(FRONT - 2, 0, 0), Vector3.new(-1, 0, 0))
	local width = HALF_WIDTH + 2 - DOOR_HALF
	for _, side in { -1, 1 } do
		local x = side * (DOOR_HALF + width / 2)
		Kit.block(
			parent,
			"Front",
			Vector3.new(width, FACE_HEIGHT, 1.4),
			Kit.place(frame, x, FACE_HEIGHT / 2, -0.7),
			TEAL,
			Enum.Material.Plaster,
			true
		)
		Street.window(parent, frame, x, 5.4, width - 5, 6.4, true)
		Street.window(parent, frame, x, 17, 3.4, 4.4, side < 0)
		-- strips side by side, never one cloth laid on another
		local span, strips = width - 3, 9
		for i = 1, strips do
			local stripAt = Kit.place(frame, x - span / 2 + (i - 0.5) * span / strips, 9.8, 1.5)
				* CFrame.Angles(math.rad(-24), 0, 0)
			Kit.block(
				parent,
				"Awning",
				Vector3.new(span / strips, 0.25, 3.4),
				stripAt,
				if i % 2 == 1 then Kit.CREAM else Kit.WINE,
				Enum.Material.Fabric
			)
		end
		Kit.block(
			parent,
			"DoorPost",
			Vector3.new(0.8, DOOR_TOP, 2.6), -- proud of the wall on both sides
			Kit.place(frame, side * (DOOR_HALF - 0.4), DOOR_TOP / 2, -1),
			Kit.WOOD_DARK,
			WOOD
		)
	end
	Kit.block(
		parent,
		"Front",
		Vector3.new(DOOR_HALF * 2, FACE_HEIGHT - DOOR_TOP, 1.4),
		Kit.place(frame, 0, (FACE_HEIGHT + DOOR_TOP) / 2, -0.7),
		TEAL,
		Enum.Material.Plaster
	)
	Kit.block(
		parent,
		"DoorHead",
		Vector3.new(DOOR_HALF * 2, 0.8, 2.6),
		Kit.place(frame, 0, DOOR_TOP, -1), -- half below the wall over the door, so their undersides differ
		Kit.WOOD_DARK,
		WOOD
	)
	Kit.block(
		parent,
		"Cornice",
		Vector3.new(HALF_WIDTH * 2 + 5, 1, 1.6),
		Kit.place(frame, 0, FACE_HEIGHT, 0.2),
		Kit.STONE,
		Enum.Material.Slate
	)
	Street.sign(parent, frame, 0, 13.4, 16, 3, "WARDROBE")
	Street.bulbs(parent, frame, -8.4, 8.4, 15.3, 0.5, 14)
	local glow = Kit.block(parent, "SignGlow", Vector3.new(1, 1, 1), Kit.place(frame, 0, 13, 3), Kit.GLOW)
	glow.Transparency = 1
	Kit.light(glow, 1, 26)
end

-- The round stage in the middle where you try things on, lit from above.
local function stage(parent: Instance)
	local at = Vector3.new(FRONT + 16, Kit.FLOOR_Y, 0)
	local platform = Kit.post(parent, "Stage", 8, 0.6, at + Vector3.new(0, 0.3, 0), Kit.WOOD_DARK, WOOD, true)
	Kit.post(parent, "StageRim", 8.4, Kit.STEP * 3, at + Vector3.new(0, Kit.STEP * 1.5, 0), Kit.BRASS, METAL, true) -- clear of the rug
	local lamp = Kit.block(
		parent,
		"Spotlight",
		Vector3.new(0.8, 0.5, 0.8),
		at + Vector3.new(0, Kit.HEIGHT - 0.3, 0),
		Kit.IRON,
		METAL
	)
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Bottom
	spot.Angle = 46
	spot.Range = 20
	spot.Brightness = 2
	spot.Color = Kit.GLOW
	spot.Shadows = false
	spot.Parent = lamp
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OpenShop"
	prompt.ActionText = "Wardrobe"
	prompt.ObjectText = ""
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = platform
end

-- Jars of light on a shelf: one for each aura the shop sells.
local function auraShelf(parent: Instance, frame: CFrame)
	local glows = {
		Color3.fromRGB(255, 150, 70),
		Color3.fromRGB(150, 210, 255),
		Color3.fromRGB(110, 230, 120),
		Color3.fromRGB(150, 100, 230),
		Color3.fromRGB(255, 220, 130),
	}
	Kit.block(parent, "Shelf", Vector3.new(12, 0.3, 1.6), Kit.place(frame, 0, 6.4, 0.8), Kit.WOOD_DARK, WOOD)
	for i, color in glows do
		local x = (i - 3) * 2.2
		local jar = Kit.post(
			parent,
			"Jar",
			1.2,
			1.6,
			Kit.place(frame, x, 7.4, 0.8),
			Color3.fromRGB(210, 230, 240),
			Enum.Material.Glass
		)
		jar.Transparency = 0.6
		Kit.ball(parent, "JarLight", 0.7, Kit.place(frame, x, 7.3, 0.8), color, Enum.Material.Neon)
		Kit.post(parent, "JarLid", 1.3, 0.2, Kit.place(frame, x, 8.3, 0.8), Kit.BRASS, METAL)
	end
end

-- A shop counter with a brass till.
local function counter(parent: Instance, frame: CFrame, x: number)
	Kit.block(parent, "Counter", Vector3.new(9, 3.4, 2.4), Kit.place(frame, x, 1.7, 4), Kit.WOOD, WOOD, true)
	Kit.block(parent, "CounterTop", Vector3.new(9.4, 0.25, 2.8), Kit.place(frame, x, 3.5, 4), Kit.WOOD_DARK, WOOD)
	Kit.block(parent, "Till", Vector3.new(1.6, 1.1, 1.3), Kit.place(frame, x - 2.6, 4.2, 4), Kit.BRASS, METAL)
	Kit.block(parent, "TillTop", Vector3.new(1.3, 0.5, 0.9), Kit.place(frame, x - 2.6, 4.95, 3.9), Kit.BRASS, METAL)
	Fittings.tableLamp(parent, Kit.place(frame, x + 3, 3.63, 4))
end

function Shop.build(lobby: Instance): Model
	local model = Kit.group(lobby, "Shop")
	shell(model)
	face(Kit.group(model, "Face"))
	stage(model)
	local back = Kit.wall(Vector3.new(FRONT + DEPTH, 0, 0), Vector3.new(-1, 0, 0))
	Features.animalsOnShow(model, back)
	local north = Kit.wall(Vector3.new(FRONT + DEPTH / 2, 0, -HALF_WIDTH), Vector3.new(0, 0, 1))
	local south = Kit.wall(Vector3.new(FRONT + DEPTH / 2, 0, HALF_WIDTH), Vector3.new(0, 0, -1))
	auraShelf(model, north)
	Fittings.bookcase(model, north, -13, 5, 11)
	counter(model, south, 8)
	Fittings.bookcase(model, south, -13, 5, 12)
	Fittings.plant(model, Vector3.new(FRONT + 3, Kit.FLOOR_Y, -HALF_WIDTH + 3))
	Fittings.plant(model, Vector3.new(FRONT + 3, Kit.FLOOR_Y, HALF_WIDTH - 3))
	return model
end

return Shop
