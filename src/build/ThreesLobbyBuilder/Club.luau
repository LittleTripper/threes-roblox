--!strict
--[[
	Club — the card club on the north side of the square.

	One big room, not four small ones: a wide aisle runs from the front door to
	a fireplace, with two card tables on each side. Low panelled walls mark each
	table's bay, so from anywhere you can see across the whole club and who is
	playing where. Over each bay's opening is its suit and four small lamps the
	game lights as its seats fill.
]]

local Features = require(script.Parent.Features)
local Fittings = require(script.Parent.Fittings)
local Kit = require(script.Parent.Kit)
local Street = require(script.Parent.Street)

local Club = {}

export type Bay = { sx: number, row: number, suit: string, name: string, wall: Color3, ink: Color3 }

local RED = Color3.fromRGB(176, 44, 48)
local BLACK = Color3.fromRGB(38, 34, 40)

-- In table order. `sx` is the side of the aisle, `row` 1 the bays by the door, 2 the bays by the fire.
Club.BAYS = {
	{ sx = -1, row = 1, suit = "♠", name = "Spades", wall = Color3.fromRGB(30, 62, 62), ink = BLACK },
	{ sx = 1, row = 1, suit = "♥", name = "Hearts", wall = Color3.fromRGB(96, 32, 40), ink = RED },
	{ sx = -1, row = 2, suit = "♦", name = "Diamonds", wall = Color3.fromRGB(36, 46, 88), ink = RED },
	{ sx = 1, row = 2, suit = "♣", name = "Clubs", wall = Color3.fromRGB(34, 72, 48), ink = BLACK },
} :: { Bay }

local FRONT = -62 -- z of the inside of the front wall
local DEPTH = 66 -- the room runs back this far from it
local HALF_WIDTH = 36
local AISLE = 6 -- the aisle is this wide either side of the middle
local BAY_DEPTH = DEPTH / 2
local OPENING = 10 -- width of the way into a bay
local DOOR_HALF, DOOR_TOP = 7, 11.5
local DOOR_HEAD = 0.8 -- how tall the board over the door is
local DIVIDER_HALF = 0.5 -- half the thickness of the low wall between the two rows of bays
local FIRESIDE_GAP = 3.6 -- studs the aisle runner stops before the wall end, clear of the fireside rug
local PILASTER_TOP = 13 -- the stone uprights beside the door
local FACE_HEIGHT = 30 -- the front the square sees is taller than the room behind it
local PIP_OFF = Color3.fromRGB(70, 56, 40)
local WOOD = Enum.Material.Wood

-- Where table `index` stands. The game service puts its tables here.
function Club.tableSpot(index: number): Vector3
	local bay = Club.BAYS[index]
	local z = FRONT - (bay.row - 0.5) * BAY_DEPTH
	return Vector3.new(bay.sx * (AISLE + HALF_WIDTH) / 2, 0.1, z)
end

local function papered(part: Part): Part
	return Kit.texture(part, Enum.Material.Plaster, Kit.WALLPAPER)
end

local function shell(parent: Instance)
	local h = Kit.HEIGHT
	local midY = Kit.FLOOR_Y + h / 2
	local back = FRONT - DEPTH
	local midZ = (FRONT + back) / 2
	local floor = Kit.block(
		parent,
		"Floor",
		Vector3.new(HALF_WIDTH * 2 + 4, 1, DEPTH + 4),
		Vector3.new(0, Kit.FLOOR_Y - 0.5, midZ),
		Color3.fromRGB(66, 64, 66),
		nil,
		true
	)
	Kit.texture(floor, Enum.Material.WoodPlanks, Kit.PARQUET)
	floor.CastShadow = false
	Kit.block(
		parent,
		"Ceiling",
		Vector3.new(HALF_WIDTH * 2 + 4, 1, DEPTH + 3.5), -- stops short of the brick front
		Vector3.new(0, Kit.FLOOR_Y + h + 0.5, midZ - 0.25),
		Kit.PLASTER,
		Enum.Material.Plaster,
		true
	)
	papered(
		Kit.block(
			parent,
			"Wall",
			Vector3.new(HALF_WIDTH * 2 + 4, h, 2),
			Vector3.new(0, midY, back - 1),
			Kit.PAPER,
			nil,
			true
		)
	)
	for _, sx in { -1, 1 } do
		papered(
			Kit.block(
				parent,
				"Wall",
				Vector3.new(2, h, DEPTH),
				Vector3.new(sx * (HALF_WIDTH + 1), midY, midZ),
				Kit.PAPER,
				nil,
				true
			)
		)
		-- inside of the front wall, either side of the door
		local width = HALF_WIDTH - DOOR_HALF
		papered(
			Kit.block(
				parent,
				"Wall",
				Vector3.new(width, h, 0.6),
				Vector3.new(sx * (DOOR_HALF + width / 2), midY, FRONT + 0.3),
				Kit.PAPER,
				nil,
				true
			)
		)
	end
	papered(
		Kit.block(
			parent,
			"Wall",
			Vector3.new(DOOR_HALF * 2, h - DOOR_TOP, 0.6),
			Vector3.new(0, Kit.FLOOR_Y + (h + DOOR_TOP) / 2, FRONT + 0.3),
			Kit.PAPER
		)
	)
	-- beams across the ceiling, and three lamps down the aisle
	for i = 0, 4 do
		local z = FRONT - 4 - i * (DEPTH - 8) / 4
		Kit.block(
			parent,
			"Beam",
			Vector3.new(HALF_WIDTH * 2, 0.9, 1.3),
			Vector3.new(0, Kit.FLOOR_Y + h - 0.45, z),
			Kit.WOOD_DARK,
			WOOD
		)
	end
	for _, sx in { -1, 1 } do
		Kit.block(
			parent,
			"Beam",
			Vector3.new(1.3, 1.3, DEPTH), -- deeper than the beams it carries, so their undersides differ
			Vector3.new(sx * AISLE, Kit.FLOOR_Y + h - 0.65, midZ),
			Kit.WOOD_DARK,
			WOOD
		)
	end
	for i = 0, 2 do
		Features.pendant(parent, Vector3.new(0, Kit.FLOOR_Y + h, FRONT - 11 - i * 22), 0.8, 36)
	end
	local runner = Kit.block(
		parent,
		"Runner",
		-- stops short of the fireside rug: two carpets never lie one over the other
		Vector3.new(7, Kit.STEP, DEPTH - 18 - FIRESIDE_GAP),
		Vector3.new(0, Kit.FLOOR_Y + Kit.STEP / 2, midZ + 4 + FIRESIDE_GAP / 2),
		Kit.WINE,
		nil,
		true
	)
	Kit.texture(runner, Enum.Material.Carpet, Kit.CARPET)
end

-- What the square sees: a tall brick front with the club's name in lights over the door.
local function face(parent: Instance)
	local frame = Kit.wall(Vector3.new(0, 0, FRONT + 2), Vector3.new(0, 0, 1))
	local brick = Color3.fromRGB(78, 40, 40)
	local width = HALF_WIDTH + 2 - DOOR_HALF
	for _, sx in { -1, 1 } do
		local x = sx * (DOOR_HALF + width / 2)
		Kit.block(
			parent,
			"Front",
			Vector3.new(width, FACE_HEIGHT, 1.4),
			Kit.place(frame, x, FACE_HEIGHT / 2, -0.7),
			brick,
			Enum.Material.Brick,
			true
		)
		Kit.block(
			parent,
			"Pilaster",
			Vector3.new(2, PILASTER_TOP, 0.6), -- stops under the sign, which runs across both
			Kit.place(frame, sx * (DOOR_HALF + 1), PILASTER_TOP / 2, 0.3),
			Kit.STONE,
			Enum.Material.Slate
		)
		Kit.block(
			parent,
			"Pilaster",
			Vector3.new(2, FACE_HEIGHT, 0.6),
			Kit.place(frame, sx * (HALF_WIDTH + 1), FACE_HEIGHT / 2, 0.3),
			Kit.STONE,
			Enum.Material.Slate
		)
		Street.window(parent, frame, sx * 22, 6, 13, 7, true)
		Street.window(parent, frame, sx * 22, 25, 4, 5, true, true)
		Street.window(parent, frame, sx * 31, 25, 4, 5, sx > 0, true)
		Street.awning(parent, frame, sx * 22, 11.6, 15, Kit.WINE, 3.6, 3.4)
	end
	Kit.block(
		parent,
		"Front",
		Vector3.new(DOOR_HALF * 2, FACE_HEIGHT - DOOR_TOP, 1.4),
		Kit.place(frame, 0, (FACE_HEIGHT + DOOR_TOP) / 2, -0.7),
		brick,
		Enum.Material.Brick
	)
	Kit.block(
		parent,
		"Cornice",
		Vector3.new(HALF_WIDTH * 2 + 5, 1, 1.6),
		Kit.place(frame, 0, FACE_HEIGHT, 0.2),
		Kit.STONE,
		Enum.Material.Slate
	)
	-- the name in lights
	Street.sign(parent, frame, 0, 17.5, 30, 7, "THREES")
	Street.bulbs(parent, frame, -15.4, 15.4, 21.5, 0.5, 26)
	Street.bulbs(parent, frame, -15.4, 15.4, 13.5, 0.5, 26)
	local glow = Kit.block(parent, "SignGlow", Vector3.new(1, 1, 1), Kit.place(frame, 0, 17, 4), Kit.GLOW)
	glow.Transparency = 1
	Kit.light(glow, 1.2, 30)
	-- door surround and a step
	for _, sx in { -1, 1 } do
		Kit.block(
			parent,
			"DoorPost",
			Vector3.new(0.8, DOOR_TOP - DOOR_HEAD / 2, 2.6), -- proud of the wall on both sides; up to the head
			Kit.place(frame, sx * (DOOR_HALF - 0.4), (DOOR_TOP - DOOR_HEAD / 2) / 2, -1),
			Kit.WOOD_DARK,
			WOOD
		)
	end
	Kit.block(
		parent,
		"DoorHead",
		Vector3.new(DOOR_HALF * 2, DOOR_HEAD, 2.6 + Kit.STEP * 2), -- sits on the posts, a step proud of them
		Kit.place(frame, 0, DOOR_TOP, -1), -- half below the wall over the door, so their undersides differ
		Kit.WOOD_DARK,
		WOOD
	)
	local mat = Kit.block(
		parent,
		"Doormat",
		Vector3.new(10, Kit.STEP * 2, 4),
		Kit.place(frame, 0, Kit.STEP, 2.4),
		Kit.WINE,
		nil,
		true
	)
	Kit.texture(mat, Enum.Material.Carpet, Kit.CARPET)
end

-- A low panelled wall with a wood cap, between two points on the floor.
local function lowWall(parent: Instance, from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local middle = (from + to) / 2
	local frame = CFrame.lookAt(middle, to)
	local h = Kit.WAINSCOT
	Kit.block(
		parent,
		"LowWall",
		Vector3.new(1, h, length),
		frame * CFrame.new(0, Kit.FLOOR_Y + h / 2 - middle.Y, 0),
		Kit.WOOD,
		WOOD,
		true
	)
	Kit.block(
		parent,
		"LowWallCap",
		Vector3.new(1.5, 0.3 + Kit.STEP, length),
		frame * CFrame.new(0, Kit.FLOOR_Y + h + (0.3 + Kit.STEP) / 2 - middle.Y, 0),
		Kit.WOOD_DARK,
		WOOD
	)
end

local function bay(parent: Instance, index: number, spec: Bay)
	local model = Kit.group(parent, spec.name .. "Bay")
	model:SetAttribute("Table", index)
	local sx = spec.sx
	local near = FRONT - (spec.row - 1) * BAY_DEPTH -- the bay's edge toward the door
	local far = near - BAY_DEPTH
	local middle = (near + far) / 2
	local centre = Club.tableSpot(index)

	-- along the aisle: low walls with a way in between two posts that carry the suit and its lamps
	local aisleX = sx * AISLE
	-- the walls stop at the faces of the posts
	local post = 1.6
	lowWall(model, Vector3.new(aisleX, 0, near - 0.5), Vector3.new(aisleX, 0, middle + OPENING / 2 + post / 2))
	lowWall(model, Vector3.new(aisleX, 0, middle - OPENING / 2 - post / 2), Vector3.new(aisleX, 0, far + 0.5))
	for _, dz in { -OPENING / 2, OPENING / 2 } do
		Kit.block(
			model,
			"Post",
			Vector3.new(post, Kit.HEIGHT, post), -- wider than the beam they hold up
			Vector3.new(aisleX, Kit.FLOOR_Y + Kit.HEIGHT / 2, middle + dz),
			Kit.WOOD,
			WOOD,
			true
		)
	end
	Kit.block(
		model,
		"Header",
		Vector3.new(1.1, 1.2, OPENING),
		Vector3.new(aisleX, Kit.FLOOR_Y + 11, middle),
		Kit.WOOD,
		WOOD
	)
	local aisleSide = Kit.wall(Vector3.new(aisleX - sx * 0.55, 0, middle), Vector3.new(-sx, 0, 0))
	Kit.block(model, "PlaqueBack", Vector3.new(3, 2.6, 0.2), Kit.place(aisleSide, 0, 13.2, 0.1), Kit.WOOD_DARK, WOOD)
	-- the card stands on the front of its board only: the pair is seen from behind too
	local plaque = Kit.block(
		model,
		"Plaque",
		Vector3.new(2.5, 2.1, Kit.STEP),
		Kit.place(aisleSide, 0, 13.2, 0.2 + Kit.STEP / 2),
		Kit.CREAM
	)
	Kit.paint(plaque, spec.suit, spec.ink, 0.85)
	local pips = Kit.group(model, "DoorPips")
	for seat = 1, 4 do
		Kit.ball(pips, "Pip" .. seat, 0.5, Kit.place(aisleSide, (seat - 2.5) * 0.9, 11, 0.2), PIP_OFF)
	end
	-- between the two bays on this side: a low wall with plants on it
	if spec.row == 1 then
		lowWall(model, Vector3.new(sx * (AISLE + 0.5), 0, far), Vector3.new(sx * HALF_WIDTH, 0, far))
		for _, x in { 12, 21, 30 } do
			Kit.ball(model, "Leaves", 1.8, Vector3.new(sx * x, Kit.FLOOR_Y + Kit.WAINSCOT + 1.1, far), Kit.LEAF)
			Kit.post(
				model,
				"Pot",
				1.1,
				0.6,
				Vector3.new(sx * x, Kit.FLOOR_Y + Kit.WAINSCOT + 0.6, far),
				Color3.fromRGB(150, 84, 58)
			)
		end
	end

	-- the outer wall: panelling in the bay's colour, a sideboard under a wide picture, lamps
	local outer = Kit.wall(Vector3.new(sx * HALF_WIDTH, 0, middle), Vector3.new(-sx, 0, 0))
	-- at the end where the two rows of bays meet there is a low wall across: the panelling
	-- stops at its face rather than running half a stud into it
	local toFar = math.sign(far - near)
	local panelNear = if spec.row == 1 then near else near + toFar * DIVIDER_HALF
	local panelFar = if spec.row == 1 then far - toFar * DIVIDER_HALF else far
	Fittings.wainscot(
		model,
		Vector3.new(sx * HALF_WIDTH, 0, panelNear),
		Vector3.new(sx * HALF_WIDTH, 0, panelFar),
		Vector3.new(-sx, 0, 0),
		spec.wall
	)
	Fittings.sideboard(model, outer, 0)
	Fittings.picture(model, outer, 0, 10, "♠ ♥ ♦ ♣", Color3.fromRGB(90, 60, 44), 6.2, 2.6)
	Fittings.sconce(model, outer, -11, 9)
	Fittings.sconce(model, outer, 11, 9)
	-- the end wall (front wall for the first row, back wall for the second)
	local endZ = if spec.row == 1 then near else far
	local intoRoom = Vector3.new(0, 0, if spec.row == 1 then -1 else 1)
	local endWall = Kit.wall(Vector3.new(centre.X, 0, endZ), intoRoom)
	Fittings.wainscot(
		model,
		Vector3.new(sx * (if spec.row == 1 then DOOR_HALF else AISLE), 0, endZ),
		Vector3.new(sx * HALF_WIDTH, 0, endZ),
		intoRoom,
		spec.wall,
		true -- it stops against the outer wall's panelling
	)
	Fittings.picture(model, endWall, -5, 9.6, spec.suit, spec.ink)
	Fittings.picture(model, endWall, 5, 9.6, "3", Color3.fromRGB(150, 110, 48))
	Fittings.sconce(model, endWall, -11.5, 9)
	Fittings.sconce(model, endWall, 11.5, 9)
	Fittings.plant(model, Vector3.new(sx * (HALF_WIDTH - 2.6), Kit.FLOOR_Y, endZ + intoRoom.Z * 2.6))
	Fittings.rug(model, centre, 25, spec.wall:Lerp(Color3.new(0, 0, 0), 0.25))
end

function Club.build(lobby: Instance): Model
	local model = Kit.group(lobby, "Club")
	shell(model)
	face(Kit.group(model, "Face"))
	for index, spec in ipairs(Club.BAYS) do
		bay(model, index, spec)
	end
	local back = Kit.wall(Vector3.new(0, 0, FRONT - DEPTH), Vector3.new(0, 0, 1))
	Features.fireplace(Kit.group(model, "Fireplace"), back, AISLE)
	return model
end

return Club
