--!strict
--[[
	Features — the larger set pieces: the fireplace, the animals on show, and
	the hanging lamp.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared:WaitForChild("Catalog"))
local Looks = require(shared:WaitForChild("Looks"))

local Fittings = require(script.Parent.Fittings)
local Kit = require(script.Parent.Kit)

local Features = {}

local WOOD = Enum.Material.Wood
local METAL = Enum.Material.Metal
local NEON = Enum.Material.Neon
local STONE = Color3.fromRGB(70, 64, 62)
local FIRE = Color3.fromRGB(255, 150, 70)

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

local FIRESIDE_CHAIR_X = 3 -- how far each fireside armchair sits from the middle of the aisle

-- A fireplace on the wall `frame`, with two armchairs turned toward it. The panelling
-- beside it runs `reach` studs to either side.
function Features.fireplace(parent: Instance, frame: CFrame, reach: number)
	local height = Kit.HEIGHT
	local function paper(name: string, size: Vector3, at: CFrame)
		Kit.texture(Kit.block(parent, name, size, at, Kit.PAPER, nil, true), Enum.Material.Plaster, Kit.WALLPAPER)
	end
	-- chimney breast, built around the opening
	for _, side in { -1, 1 } do
		paper("ChimneyPier", Vector3.new(3, height, 2), Kit.place(frame, side * 4, height / 2, 1))
		-- the jambs stop under the lintel, which is a step wider and prouder than they are
		local jambAt = Kit.place(frame, side * 3, 2.475, 2.15)
		Kit.block(parent, "FireJamb", Vector3.new(1.2, 4.95, 0.4), jambAt, STONE, Enum.Material.Marble)
	end
	paper("ChimneyBreast", Vector3.new(5, height - 5, 2), Kit.place(frame, 0, (height + 5) / 2, 1))
	Kit.block(
		parent,
		"FireLintel",
		Vector3.new(7.2 + Kit.STEP * 2, 1.1, 0.4 + Kit.STEP),
		Kit.place(frame, 0, 5.5, 2.15 + Kit.STEP / 2),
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
	panel(parent, frame, -reach, -5.5)
	panel(parent, frame, 5.5, reach)
	-- two armchairs turned toward the fire, a table between them
	-- far enough out that the rug's border stops short of the hearth stone
	local rugAt = Kit.place(frame, 0, 0, 10.4).Position
	Fittings.rug(parent, rugAt, 10, Color3.fromRGB(40, 58, 60))
	-- The aisle is narrow here: the chairs sit close in and turn only a little toward the
	-- fire, so no corner of one reaches the posts and low walls of the bays either side.
	-- chairs and table stand on the rug, not through it
	local onRug = Kit.STEP * 2
	for _, side in { -1, 1 } do
		local chairAt = Kit.place(frame, side * FIRESIDE_CHAIR_X, onRug, 9.5).Position
		local toward = Kit.place(frame, side * (FIRESIDE_CHAIR_X - 1.1), onRug, 2).Position
		Fittings.armchair(parent, CFrame.lookAt(chairAt, toward), Color3.fromRGB(88, 52, 36))
	end
	local tableAt = Kit.place(frame, 0, onRug, 10.5)
	Fittings.sideTable(parent, tableAt, 1.8)
	Kit.block(
		parent,
		"DeckBox",
		Vector3.new(0.75, 0.26, 1.05),
		tableAt * CFrame.new(0.2, 2.32, 0) * CFrame.Angles(0, 0.5, 0),
		Kit.WINE
	)
end

-- Every character the shop sells, on plinths in front of a curtain.
local SHOW_SPACING = 4.8 -- studs between neighbours on show: room for a wave

function Features.animalsOnShow(parent: Instance, frame: CFrame)
	local velvet = Enum.Material.Fabric
	for i = 1, 24 do
		local proud = i % 2 == 0
		local color = if proud then Kit.WINE else Kit.WINE:Lerp(Color3.new(0, 0, 0), 0.3)
		local at = Kit.place(frame, i - 12.5, 6.2, if proud then 0.3 else 0.18)
		Kit.block(parent, "Curtain", Vector3.new(1, 12.4, if proud then 0.6 else 0.36), at, color, velvet)
	end
	Kit.block(parent, "CurtainPelmet", Vector3.new(24, 1.3, 0.9), Kit.place(frame, 0, 13, 0.45), Kit.WOOD_DARK, WOOD)
	Kit.block(parent, "CurtainRail", Vector3.new(24, 0.16, 0.16), Kit.place(frame, 0, 12.3, 0.95), Kit.BRASS, METAL)

	-- one plinth for every character the shop sells: the back row stands taller
	local template = ServerStorage:FindFirstChild("ThreesTableTemplate")
	local centre = template and template:FindFirstChild("Origin")
	local characters = Catalog.ofKind(Catalog.CHARACTER)
	local perRow = math.ceil(#characters / 2)
	for index, item in ipairs(characters) do
		local back = index > perRow
		local column = if back then index - perRow else index
		local inRow = if back then #characters - perRow else perRow
		-- the rows are staggered, so everyone in the back row looks out between two in the front
		local x = (column - (inRow + 1) / 2) * SHOW_SPACING + (if back then SHOW_SPACING / 4 else -SHOW_SPACING / 4)
		-- no two neighbours stand at the same height, so the rows do not read as a shelf
		local height = (if back then 5 else 0.6) + (index * 2 % 3) * 0.4
		local stand = Kit.place(frame, x, 0, if back then 2.8 else 8)
		Kit.post(parent, "Plinth", 3.6, height, stand * CFrame.new(0, height / 2, 0), Kit.WOOD_DARK, WOOD, true)
		Kit.post(parent, "PlinthTop", 3.9, 0.18, stand * CFrame.new(0, height + 0.09, 0), Kit.BRASS, METAL)
		local animal = template and item.bot and template:FindFirstChild("Bot" .. item.bot)
		if animal and animal:IsA("Model") and centre and centre:IsA("BasePart") then
			-- keep the way it faces its table, turned to face the room instead
			local pivot = animal:GetPivot()
			local toTable = Vector3.new(centre.Position.X, pivot.Position.Y, centre.Position.Z)
			local facing = CFrame.lookAt(pivot.Position, toTable):ToObjectSpace(pivot)
			local copy = animal:Clone()
			copy.Name = "Character_" .. item.id
			Looks.tint(copy, item.tint)
			copy:PivotTo(stand * CFrame.new(0, height + 0.18, 0) * facing.Rotation)
			copy.Parent = parent
			local plateAt = stand * CFrame.new(0, height - 0.5, -1.82)
			local plate = Kit.block(parent, "NamePlate", Vector3.new(2.4, 0.6, 0.12), plateAt, Kit.BRASS, METAL)
			Kit.paint(plate, item.name, Color3.fromRGB(40, 28, 16), 0.8)
		end
	end
	-- a row of spotlights over them
	for i = 1, perRow do
		local x = (i - (perRow + 1) / 2) * SHOW_SPACING
		local lamp = Kit.block(
			parent,
			"Spotlight",
			Vector3.new(0.7, 0.5, 0.7),
			Kit.place(frame, x, Kit.HEIGHT - 0.5, 6.5),
			Kit.IRON,
			METAL
		)
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Angle = 60
		spot.Range = 18
		spot.Brightness = 1.6
		spot.Color = Kit.GLOW
		spot.Shadows = false
		spot.Parent = lamp
	end
end

local ARM = 0.16 -- how thick a pendant's arms are

-- A brass lamp with four bulbs hanging from the ceiling. `at` is the point on the ceiling.
function Features.pendant(parent: Instance, at: Vector3, brightness: number, range: number)
	Kit.block(parent, "PendantCord", Vector3.new(0.14, 2.2, 0.14), at - Vector3.new(0, 1.1, 0), Kit.IRON, METAL)
	Kit.post(parent, "PendantRose", 1.4, 0.5, at - Vector3.new(0, 2.3, 0), Kit.BRASS, METAL)
	for i = 1, 4 do
		local turn = CFrame.new(at - Vector3.new(0, 2.6, 0)) * CFrame.Angles(0, math.pi / 4 + i * math.pi / 2, 0)
		if i <= 2 then
			-- the second arm crosses under the first rather than through it
			local arm = turn * CFrame.new(0, -(i - 1) * ARM, 0)
			Kit.block(parent, "PendantArm", Vector3.new(4.2, ARM, ARM), arm, Kit.BRASS, METAL)
		end
		local bulb = Kit.ball(parent, "PendantBulb", 0.8, turn * CFrame.new(2, -0.15, 0), Kit.GLOW, NEON)
		if i == 1 then
			Kit.light(bulb, brightness, range)
		end
	end
end

return Features
