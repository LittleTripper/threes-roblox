--!strict
--[[
	Hall — the cross-shaped lounge between the card rooms. You arrive in the
	middle; each arm ends in something worth walking over to:

		north  a fireplace with two armchairs
		south  the front door
		west   the three cards with a rule of their own, between bookcases
		east   the house animals on show (the start of a wardrobe)
]]

local ServerStorage = game:GetService("ServerStorage")

local Fittings = require(script.Parent.Fittings)
local Kit = require(script.Parent.Kit)

local Hall = {}

local WOOD = Enum.Material.Wood
local METAL = Enum.Material.Metal
local NEON = Enum.Material.Neon
local TEAL = Color3.fromRGB(58, 150, 150)
local ORANGE = Color3.fromRGB(214, 110, 44)
local STONE = Color3.fromRGB(70, 64, 62)
local FIRE = Color3.fromRGB(255, 150, 70)

-- The wall frame at the end of an arm. `x` runs along the wall from -INNER to INNER.
local function endWall(dx: number, dz: number): CFrame
	return Kit.wall(Vector3.new(dx * Kit.HALF, 0, dz * Kit.HALF), Vector3.new(-dx, 0, -dz))
end

-- Panelling along part of an end wall.
local function panel(parent: Instance, frame: CFrame, fromX: number, toX: number)
	local from = Kit.place(frame, fromX, 0, 0).Position
	local to = Kit.place(frame, toX, 0, 0).Position
	Fittings.wainscot(parent, from, to, frame.LookVector, Kit.WOOD)
end

local function flames(parent: Instance, at: CFrame)
	local source = Kit.block(parent, "Flames", Vector3.new(2.6, 0.2, 0.8), at, FIRE)
	source.Transparency = 1
	local fire = Instance.new("ParticleEmitter")
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 214, 130), Color3.fromRGB(220, 70, 30))
	fire.LightEmission = 0.8
	fire.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.3),
		NumberSequenceKeypoint.new(1, 0.2),
	})
	fire.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	fire.Lifetime = NumberRange.new(0.6, 1.1)
	fire.Rate = 22
	fire.Speed = NumberRange.new(2.2, 3.4)
	fire.SpreadAngle = Vector2.new(12, 12)
	fire.Rotation = NumberRange.new(-25, 25)
	fire.EmissionDirection = Enum.NormalId.Top
	fire.Parent = source
	Kit.light(source, 1.3, 24, FIRE)
end

local function fireplace(parent: Instance, frame: CFrame)
	local height = Kit.HEIGHT
	local function paper(name: string, size: Vector3, at: CFrame)
		Kit.texture(Kit.block(parent, name, size, at, Kit.PAPER, nil, true), Enum.Material.Plaster, Kit.WALLPAPER)
	end
	-- chimney breast, built around the opening
	for _, side in { -1, 1 } do
		paper("ChimneyPier", Vector3.new(3, height, 2), Kit.place(frame, side * 4, height / 2, 1))
		local jambAt = Kit.place(frame, side * 3, 2.8, 2.15)
		Kit.block(parent, "FireJamb", Vector3.new(1.2, 5.6, 0.4), jambAt, STONE, Enum.Material.Marble)
	end
	paper("ChimneyBreast", Vector3.new(5, height - 5, 2), Kit.place(frame, 0, (height + 5) / 2, 1))
	Kit.block(
		parent,
		"FireLintel",
		Vector3.new(7.2, 1.1, 0.4),
		Kit.place(frame, 0, 5.5, 2.15),
		STONE,
		Enum.Material.Marble
	)
	Kit.block(parent, "FireBack", Vector3.new(5, 5, 0.3), Kit.place(frame, 0, 2.5, 0.15), Kit.IRON, Enum.Material.Brick)
	Kit.block(parent, "Mantel", Vector3.new(9, 0.4, 1.4), Kit.place(frame, 0, 6.3, 2.5), Kit.WOOD_DARK, WOOD)
	Kit.block(
		parent,
		"Hearth",
		Vector3.new(9, 0.25, 4.5),
		Kit.place(frame, 0, 0.12, 2.25),
		STONE,
		Enum.Material.Slate,
		true
	)
	-- the fire
	for i, x in { -0.7, 0.7, 0 } do
		local lift = if i == 3 then 0.95 else 0.5
		local turn = CFrame.Angles(0, (i - 2) * 0.25, 0)
		local log = Kit.post(
			parent,
			"Log",
			0.55,
			2.8,
			Kit.place(frame, x * 0.6, lift, 1.1) * turn * CFrame.Angles(0, 0, math.pi / 2),
			Kit.WOOD_DARK,
			WOOD
		)
		log.CastShadow = false
	end
	flames(parent, Kit.place(frame, 0, 1, 1.1))
	-- on and over the mantel
	Fittings.picture(parent, frame, 0, 10.2, "3", Color3.fromRGB(150, 110, 48), 3.6, 4.2)
	for _, x in { -3.6, 3.6 } do
		Kit.post(parent, "Candlestick", 0.5, 0.15, Kit.place(frame, x, 6.58, 2.5), Kit.BRASS, METAL)
		Kit.post(parent, "Candlestick", 0.16, 1, Kit.place(frame, x, 7.1, 2.5), Kit.BRASS, METAL)
		Kit.post(parent, "Candle", 0.24, 0.9, Kit.place(frame, x, 8, 2.5), Kit.CREAM)
		Kit.ball(parent, "CandleFlame", 0.22, Kit.place(frame, x, 8.6, 2.5), Kit.GLOW, NEON)
	end
	panel(parent, frame, -Kit.INNER, -5.5)
	panel(parent, frame, 5.5, Kit.INNER)
	Fittings.sconce(parent, frame, -8.8, 8.6)
	Fittings.sconce(parent, frame, 8.8, 8.6)
	-- two armchairs turned toward the fire, a table between them
	local rugAt = Kit.place(frame, 0, 0, 9.5).Position
	Fittings.rug(parent, rugAt, 13, Color3.fromRGB(40, 58, 60))
	local fireAt = Kit.place(frame, 0, 0, 2).Position
	for _, side in { -1, 1 } do
		local chairAt = Kit.place(frame, side * 4.6, 0, 9.5).Position
		Fittings.armchair(parent, CFrame.lookAt(chairAt, fireAt), Color3.fromRGB(88, 52, 36))
	end
	local tableAt = Kit.place(frame, 0, 0, 10.5)
	Fittings.sideTable(parent, tableAt)
	Kit.block(
		parent,
		"DeckBox",
		Vector3.new(0.75, 0.26, 1.05),
		tableAt * CFrame.new(0.2, 2.32, 0) * CFrame.Angles(0, 0.5, 0),
		Kit.WINE
	)
end

local function frontDoor(parent: Instance, frame: CFrame)
	local doorHeight = 9.6
	for _, side in { -1, 1 } do
		local leaf = Kit.place(frame, side * 2.05, doorHeight / 2, 0.25)
		Kit.block(parent, "DoorLeaf", Vector3.new(4, doorHeight, 0.4), leaf, Kit.WOOD_DARK, WOOD, true)
		for _, y in { 2.5, 7 } do
			local size = Vector3.new(2.8, if y > 5 then 4 else 3.2, 0.1)
			Kit.block(parent, "DoorPanel", size, Kit.place(frame, side * 2.05, y, 0.5), Kit.WOOD, WOOD)
		end
		Kit.ball(parent, "DoorKnob", 0.45, Kit.place(frame, side * 0.55, 4.6, 0.65), Kit.BRASS, METAL)
		Kit.block(
			parent,
			"DoorPost",
			Vector3.new(0.7, doorHeight + 2.2, 0.7),
			Kit.place(frame, side * 4.5, (doorHeight + 2.2) / 2, 0.35),
			Kit.WOOD,
			WOOD
		)
	end
	-- a fanlight over the door: it is night outside
	local night = Kit.block(
		parent,
		"Fanlight",
		Vector3.new(8.3, 1.6, 0.2),
		Kit.place(frame, 0, doorHeight + 0.95, 0.2),
		Color3.fromRGB(70, 92, 140),
		NEON
	)
	Kit.light(night, 0.35, 14, Color3.fromRGB(120, 150, 220))
	for _, x in { -2.05, 0, 2.05 } do
		Kit.block(
			parent,
			"FanlightBar",
			Vector3.new(0.14, 1.6, 0.26),
			Kit.place(frame, x, doorHeight + 0.95, 0.2),
			Kit.WOOD,
			WOOD
		)
	end
	Kit.block(
		parent,
		"DoorHead",
		Vector3.new(9.7, 0.6, 0.8),
		Kit.place(frame, 0, doorHeight + 2.05, 0.4),
		Kit.WOOD,
		WOOD
	)
	local mat = Kit.block(
		parent,
		"Doormat",
		Vector3.new(6, 0.08, 3.2),
		Kit.place(frame, 0, 0.04, 2.6),
		Color3.fromRGB(96, 78, 52)
	)
	Kit.texture(mat, Enum.Material.Carpet, Kit.CARPET)
	-- coat stand
	local stand = Kit.place(frame, 9.6, 0, 1.6)
	Kit.post(parent, "CoatStandFoot", 1.6, 0.2, stand * CFrame.new(0, 0.1, 0), Kit.WOOD_DARK, WOOD)
	Kit.post(parent, "CoatStand", 0.26, 7, stand * CFrame.new(0, 3.6, 0), Kit.WOOD_DARK, WOOD, true)
	Kit.ball(parent, "CoatStandTop", 0.5, stand * CFrame.new(0, 7.2, 0), Kit.BRASS, METAL)
	for i = 1, 4 do
		local arm = stand
			* CFrame.new(0, 6.4, 0)
			* CFrame.Angles(0, i * math.pi / 2, 0)
			* CFrame.new(0.45, 0.15, 0)
			* CFrame.Angles(0, 0, 0.5)
		Kit.block(parent, "CoatPeg", Vector3.new(0.9, 0.14, 0.14), arm, Kit.BRASS, METAL)
	end
	Kit.block(
		parent,
		"Coat",
		Vector3.new(1.3, 3.4, 0.5),
		stand * CFrame.new(0.55, 4.8, 0) * CFrame.Angles(0, 0, 0.06),
		Color3.fromRGB(52, 60, 82),
		Enum.Material.Fabric
	)
	panel(parent, frame, -Kit.INNER, -4.85)
	panel(parent, frame, 4.85, Kit.INNER)
	Fittings.sconce(parent, frame, -6.6, 8.6)
	Fittings.sconce(parent, frame, 6.6, 8.6)
	Fittings.bench(parent, frame, -8.4, 5.6)
end

-- The three numbers with a rule of their own, as on the cards themselves.
local RULES = {
	{ rank = "2", word = "ANY", color = TEAL },
	{ rank = "7", word = "LOWER", color = TEAL },
	{ rank = "10", word = "CLEAR", color = ORANGE },
}

local function rulesWall(parent: Instance, frame: CFrame)
	local ink = Color3.fromRGB(38, 34, 40)
	for i, rule in RULES do
		local x = (i - 2) * 4.9
		Fittings.picture(parent, frame, x, 9.3, rule.rank, ink, 3.2, 4.2)
		local tag = Kit.block(parent, "RuleTag", Vector3.new(3.2, 0.9, 0.2), Kit.place(frame, x, 6.1, 0.14), rule.color)
		Kit.paint(tag, rule.word, Color3.fromRGB(20, 18, 20), 0.78).Font = Enum.Font.GothamBold
		local lamp =
			Kit.block(parent, "PictureLamp", Vector3.new(2, 0.2, 0.3), Kit.place(frame, x, 12.1, 0.6), Kit.BRASS, METAL)
		Kit.light(lamp, 0.5, 9)
	end
	panel(parent, frame, -7, 7)
	Fittings.bench(parent, frame, 0, 9)
	Fittings.bookcase(parent, frame, -9.6, 4.6, 3)
	Fittings.bookcase(parent, frame, 9.6, 4.6, 7)
end

-- The house animals on plinths in front of a curtain.
local function animalsOnShow(parent: Instance, frame: CFrame)
	local velvet = Enum.Material.Fabric
	for i = 1, 24 do
		local proud = i % 2 == 0
		local color = if proud then Kit.WINE else Kit.WINE:Lerp(Color3.new(0, 0, 0), 0.3)
		local at = Kit.place(frame, i - 12.5, 6.2, if proud then 0.3 else 0.18)
		Kit.block(parent, "Curtain", Vector3.new(1, 12.4, if proud then 0.6 else 0.36), at, color, velvet)
	end
	Kit.block(parent, "CurtainPelmet", Vector3.new(24, 1.3, 0.9), Kit.place(frame, 0, 13, 0.45), Kit.WOOD_DARK, WOOD)
	Kit.block(parent, "CurtainRail", Vector3.new(24, 0.16, 0.16), Kit.place(frame, 0, 12.3, 0.95), Kit.BRASS, METAL)

	local template = ServerStorage:FindFirstChild("ThreesTableTemplate")
	local centre = template and template:FindFirstChild("Origin")
	for i = 1, 4 do
		local stand = Kit.place(frame, (i - 2.5) * 5.2, 0, 4)
		Kit.post(parent, "Plinth", 3.8, 1.1, stand * CFrame.new(0, 0.55, 0), Kit.WOOD_DARK, WOOD, true)
		Kit.post(parent, "PlinthTop", 4.1, 0.18, stand * CFrame.new(0, 1.19, 0), Kit.BRASS, METAL)
		local lamp = Kit.block(
			parent,
			"Spotlight",
			Vector3.new(0.7, 0.5, 0.7),
			stand * CFrame.new(0, Kit.HEIGHT - 0.5, 1.5),
			Kit.IRON,
			METAL
		)
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Angle = 50
		spot.Range = 16
		spot.Brightness = 1.6
		spot.Color = Kit.GLOW
		spot.Shadows = false
		spot.Parent = lamp

		local animal = template and template:FindFirstChild("Bot" .. i)
		if animal and animal:IsA("Model") and centre and centre:IsA("BasePart") then
			-- keep the way it faces its table, turned to face the room instead
			local pivot = animal:GetPivot()
			local toTable = Vector3.new(centre.Position.X, pivot.Position.Y, centre.Position.Z)
			local facing = CFrame.lookAt(pivot.Position, toTable):ToObjectSpace(pivot)
			local copy = animal:Clone()
			copy.Name = "Animal" .. i
			copy:PivotTo(stand * CFrame.new(0, 1.28, 0) * facing.Rotation)
			copy.Parent = parent
			local plate = Kit.block(
				parent,
				"NamePlate",
				Vector3.new(2.4, 0.6, 0.12),
				stand * CFrame.new(0, 0.6, -1.92),
				Kit.BRASS,
				METAL
			)
			local name = animal:GetAttribute("DisplayName")
			Kit.paint(plate, if typeof(name) == "string" then name else "", Color3.fromRGB(40, 28, 16), 0.8)
		end
	end
end

local function middle(parent: Instance)
	Fittings.rug(parent, Vector3.zero, 16, Kit.WINE)
	local top = Kit.FLOOR_Y + Kit.HEIGHT
	Kit.block(parent, "PendantCord", Vector3.new(0.14, 2.2, 0.14), Vector3.new(0, top - 1.1, 0), Kit.IRON, METAL)
	Kit.post(parent, "PendantRose", 1.4, 0.5, Vector3.new(0, top - 2.3, 0), Kit.BRASS, METAL)
	for i = 1, 4 do
		local turn = CFrame.new(0, top - 2.6, 0) * CFrame.Angles(0, math.pi / 4 + i * math.pi / 2, 0)
		if i <= 2 then
			Kit.block(parent, "PendantArm", Vector3.new(4.2, 0.16, 0.16), turn, Kit.BRASS, METAL)
		end
		local bulb = Kit.ball(parent, "PendantBulb", 0.8, turn * CFrame.new(2, -0.15, 0), Kit.GLOW, NEON)
		if i == 1 then
			Kit.light(bulb, 0.7, 34)
		end
	end
	-- posts where the arms meet, each with a plant beside it
	for _, corner in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local x, z = corner[1] * Kit.INNER, corner[2] * Kit.INNER
		local at = Vector3.new(x, Kit.FLOOR_Y + Kit.HEIGHT / 2, z)
		Kit.block(parent, "CornerPost", Vector3.new(1.5, Kit.HEIGHT, 1.5), at, Kit.WOOD, WOOD, true)
		Fittings.plant(parent, Vector3.new(x - corner[1] * 2.2, Kit.FLOOR_Y, z - corner[2] * 2.2))
	end
end

function Hall.build(lobby: Instance): Model
	local hall = Kit.group(lobby, "Hall")
	middle(hall)
	fireplace(Kit.group(hall, "Fireplace"), endWall(0, -1))
	frontDoor(Kit.group(hall, "FrontDoor"), endWall(0, 1))
	rulesWall(Kit.group(hall, "Rules"), endWall(-1, 0))
	animalsOnShow(Kit.group(hall, "Animals"), endWall(1, 0))
	return hall
end

return Hall
