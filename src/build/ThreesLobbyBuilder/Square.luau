--!strict
--[[
	Square — the town square you arrive in, at night.

	120 studs across. The fountain is in the middle, the card club fills the
	north side and the wardrobe shop the middle of the east side; everything
	else around the edge is a house front. You arrive just inside the gate on
	the south side, looking at the fountain with the club's lit sign behind it.
]]

local Fittings = require(script.Parent.Fittings)
local Kit = require(script.Parent.Kit)
local Street = require(script.Parent.Street)

local Square = {}

local PAVING_LAYERS = 3 -- the circle round the fountain stands this many steps above the cobbles

Square.HALF = 60 -- the square's edges are at +-60
Square.CLUB_HALF_WIDTH = 38 -- the club's front takes the middle of the north side
Square.SHOP_HALF_WIDTH = 22 -- and the shop's the middle of the east side
Square.GATE_WIDTH = 18

type Front = Street.Front

local BRICK = Enum.Material.Brick
local TEAL = Color3.fromRGB(52, 86, 88)
local PLUM = Color3.fromRGB(88, 56, 78)
local MUSTARD = Color3.fromRGB(150, 118, 64)
local BRICK_RED = Color3.fromRGB(110, 58, 50)
local SLATE_BLUE = Color3.fromRGB(62, 74, 100)
local CREAM = Color3.fromRGB(150, 138, 118)
local SAGE = Color3.fromRGB(84, 104, 84)
local RED_AWNING = Color3.fromRGB(132, 36, 44)
local GREEN_AWNING = Color3.fromRGB(40, 92, 70)
local BLUE_AWNING = Color3.fromRGB(44, 62, 110)

-- The frame of one side of the square: on its edge, looking in.
local function side(dx: number, dz: number): CFrame
	return Kit.wall(Vector3.new(dx * Square.HALF, 0, dz * Square.HALF), Vector3.new(-dx, 0, -dz))
end

local function ground(parent: Instance)
	local half = Square.HALF
	local skirt = 12 -- how far the cobbles run under the house fronts
	local club, shop = Square.CLUB_HALF_WIDTH, Square.SHOP_HALF_WIDTH
	local function cobbles(fromX: number, toX: number, fromZ: number, toZ: number)
		local part = Kit.block(
			parent,
			"Ground",
			Vector3.new(toX - fromX, 1, toZ - fromZ),
			Vector3.new((fromX + toX) / 2, Kit.FLOOR_Y - 0.5, (fromZ + toZ) / 2),
			Color3.fromRGB(58, 56, 62),
			Enum.Material.Cobblestone,
			true
		)
		part.CastShadow = false
	end
	-- The square itself, then a skirt under the houses. The skirt leaves out the club and
	-- the shop: their own floors are there, and two floors in one place flicker.
	cobbles(-half, half, -half, half)
	cobbles(-half - skirt, half + skirt, half, half + skirt) -- south
	cobbles(-half - skirt, -half, -half - skirt, half) -- west
	cobbles(-half, -club, -half - skirt, -half) -- north, either side of the club
	cobbles(club, half + skirt, -half - skirt, -half)
	cobbles(half, half + skirt, -half, -shop) -- east, either side of the shop
	cobbles(half, half + skirt, shop, half)

	-- Paving, each layer one step above the last: the paths, a dark kerb, then the
	-- circle round the fountain.
	local step = Kit.STEP
	local paving = Color3.fromRGB(84, 78, 76)
	local function slab(name: string, diameter: number, layers: number, color: Color3, material: Enum.Material)
		local height = step * layers
		-- solid, so feet stand on it and not in it
		local part =
			Kit.post(parent, name, diameter, height, Vector3.new(0, Kit.FLOOR_Y + height / 2, 0), color, material, true)
		part.CastShadow = false
	end
	slab("PavingRing", 50, 2, Kit.STONE_DARK, Enum.Material.Slate)
	slab("Paving", 46, PAVING_LAYERS, paving, Enum.Material.Pavement)
	local paths = {
		{ size = Vector3.new(14, step, 40), at = Vector3.new(0, Kit.FLOOR_Y + step / 2, -41) },
		{ size = Vector3.new(14, step, 40), at = Vector3.new(0, Kit.FLOOR_Y + step / 2, 41) },
		{ size = Vector3.new(40, step, 12), at = Vector3.new(41, Kit.FLOOR_Y + step / 2, 0) },
	}
	for _, path in paths do
		Kit.block(parent, "Path", path.size, path.at, paving, Enum.Material.Pavement, true).CastShadow = false
	end
end

local function fronts(parent: Instance)
	local half = Square.HALF
	local west: { Front } = {
		{ width = 22, height = 20, color = BRICK_RED, material = BRICK, sign = "BAKERY", awning = RED_AWNING },
		{ width = 18, height = 26, color = CREAM, sign = "BOOKS" },
		{ width = 20, height = 18, color = TEAL, sign = "TEA ROOM", awning = GREEN_AWNING },
		{ width = 18, height = 24, color = PLUM },
		{ width = 22, height = 20, color = MUSTARD, sign = "TOYS", awning = BLUE_AWNING },
		{ width = 20, height = 26, color = SLATE_BLUE, material = BRICK },
	}
	Street.row(parent, side(-1, 0), -half, west, 1)

	local gate = Square.GATE_WIDTH / 2
	local southLeft: { Front } = {
		{ width = 18, height = 22, color = SAGE, sign = "FLORIST", awning = GREEN_AWNING },
		{ width = 16, height = 18, color = BRICK_RED, material = BRICK },
		{ width = half - gate - 34, height = 24, color = CREAM, sign = "INN" },
	}
	local southRight: { Front } = {
		{ width = half - gate - 34, height = 20, color = SLATE_BLUE, sign = "POST" },
		{ width = 16, height = 26, color = MUSTARD },
		{ width = 18, height = 18, color = PLUM, sign = "SWEETS", awning = RED_AWNING },
	}
	local south = side(0, 1)
	Street.row(parent, south, -half, southLeft, 2)
	Street.row(parent, south, gate, southRight, 3)
	Street.gate(parent, south, Square.GATE_WIDTH)

	-- beside the club on the north side, and beside the shop on the east
	local club, shop = Square.CLUB_HALF_WIDTH, Square.SHOP_HALF_WIDTH
	local north = side(0, -1)
	Street.row(parent, north, -half, { { width = half - club, height = 24, color = TEAL, material = BRICK } }, 4)
	Street.row(parent, north, club, { { width = half - club, height = 22, color = PLUM } }, 5)
	local east = side(1, 0)
	local besideShop: { Front } = {
		{ width = 20, height = 24, color = CREAM, sign = "TAILOR", awning = BLUE_AWNING },
		{ width = half - shop - 20, height = 20, color = BRICK_RED, material = BRICK },
	}
	Street.row(parent, east, -half, besideShop, 6)
	Street.row(parent, east, shop, { besideShop[2], besideShop[1] }, 7)
end

local function dressing(parent: Instance)
	Street.fountain(parent, Vector3.new(0, Kit.FLOOR_Y, 0))
	-- lamps: a ring round the fountain, a pair at each way in
	for i = 1, 4 do
		local angle = math.pi / 4 + i * math.pi / 2
		Street.lamp(parent, Vector3.new(math.cos(angle) * 27, Kit.FLOOR_Y, math.sin(angle) * 27))
	end
	for _, x in { -11, 11 } do
		Street.lamp(parent, Vector3.new(x, Kit.FLOOR_Y, -52), 0.9)
		Street.lamp(parent, Vector3.new(x * 2, Kit.FLOOR_Y, 53), 0.9) -- wide of the gate, clear of the first view
	end
	for _, z in { -10, 10 } do
		Street.lamp(parent, Vector3.new(52, Kit.FLOOR_Y, z), 0.9)
	end
	Street.lamp(parent, Vector3.new(-52, Kit.FLOOR_Y, -24), 0.9)
	Street.lamp(parent, Vector3.new(-52, Kit.FLOOR_Y, 24), 0.9)
	-- strings of lights from the fountain lamps out to the lamps at each way in
	local top = Kit.FLOOR_Y + 12.6
	local ring = 27 * math.sqrt(0.5)
	for _, sx in { -1, 1 } do
		Street.stringLights(parent, Vector3.new(sx * ring, top, -ring), Vector3.new(sx * 11, top, -52), 2.2, 14)
		Street.stringLights(parent, Vector3.new(sx * ring, top, ring), Vector3.new(sx * 22, top, 53), 2.2, 14)
		Street.stringLights(parent, Vector3.new(sx * ring, top, -ring), Vector3.new(sx * ring, top, ring), 2.8, 18)
	end
	Street.stringLights(parent, Vector3.new(-ring, top, -ring), Vector3.new(ring, top, -ring), 2.8, 18)
	Street.stringLights(parent, Vector3.new(-ring, top, ring), Vector3.new(ring, top, ring), 2.8, 18)
	for _, sz in { -1, 1 } do
		Street.stringLights(parent, Vector3.new(ring, top, sz * ring), Vector3.new(52, top, sz * 10), 2.2, 14)
	end
	-- the house rules, on a board beside the path to the club where you pass it walking in
	Street.rulesBoard(parent, Kit.wall(Vector3.new(-15, 0, -40), Vector3.new(0.35, 0, 1).Unit))
	-- trees toward the corners
	for i, corner in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		Street.tree(parent, Vector3.new(corner[1] * 40, Kit.FLOOR_Y, corner[2] * 40), i)
	end
	Street.tree(parent, Vector3.new(-44, Kit.FLOOR_Y, 0), 9)
	-- benches round the fountain, facing it
	for i = 1, 4 do
		local angle = i * math.pi / 2 + math.pi / 4
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		-- on the paving, not sunk through it
		local onPaving = Vector3.new(0, Kit.STEP * PAVING_LAYERS, 0)
		Fittings.bench(parent, Kit.wall(out * 19, -out) + onPaving, 0, 6)
	end
end

function Square.build(lobby: Instance): Model
	local model = Kit.group(lobby, "Square")
	ground(model)
	fronts(Kit.group(model, "Fronts"))
	dressing(Kit.group(model, "Dressing"))
	return model
end

return Square
