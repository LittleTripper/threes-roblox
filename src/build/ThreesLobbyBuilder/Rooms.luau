--!strict
--[[
	Rooms — the four private card rooms, one per suit, each in its own colour.

	A room is 30 studs square in a corner of the club. It has a doorway to the
	hall with the suit over it, a wide opening you can see the hall through, and
	four small lamps over the door that the game lights as its seats fill.
]]

local Fittings = require(script.Parent.Fittings)
local Kit = require(script.Parent.Kit)

local Rooms = {}

export type Room = {
	sx: number, -- which corner: -1 or 1 along x,
	sz: number, -- and along z
	suit: string,
	name: string,
	wall: Color3,
	ink: Color3,
}

local RED = Color3.fromRGB(176, 44, 48)
local BLACK = Color3.fromRGB(38, 34, 40)

Rooms.LIST = {
	{ sx = -1, sz = -1, suit = "♠", name = "Spades", wall = Color3.fromRGB(30, 62, 62), ink = BLACK },
	{ sx = 1, sz = -1, suit = "♥", name = "Hearts", wall = Color3.fromRGB(96, 32, 40), ink = RED },
	{ sx = -1, sz = 1, suit = "♦", name = "Diamonds", wall = Color3.fromRGB(36, 46, 88), ink = RED },
	{ sx = 1, sz = 1, suit = "♣", name = "Clubs", wall = Color3.fromRGB(34, 72, 48), ink = BLACK },
} :: { Room }

local CENTRE = 27 -- a room's middle, measured from the club's middle
local DOOR_FROM, DOOR_TO, DOOR_TOP = 15.5, 24.5, 9.5
local WINDOW_FROM, WINDOW_TO, SILL, WINDOW_HEAD = 21, 33, 4.9, 9.6
local PIP_OFF = Color3.fromRGB(70, 56, 40)
local WOOD = Enum.Material.Wood

local function wallpapered(part: Part): Part
	return Kit.texture(part, Enum.Material.Plaster, Kit.WALLPAPER)
end

-- The wall with the doorway (it runs along z at x = sx * INNER).
local function doorWall(parent: Instance, room: Room)
	local sx, sz = room.sx, room.sz
	local x = sx * Kit.INNER
	local top = Kit.FLOOR_Y + Kit.HEIGHT
	local function piece(fromZ: number, toZ: number, fromY: number, toY: number)
		local size = Vector3.new(1, toY - fromY, toZ - fromZ)
		local at = Vector3.new(x, (fromY + toY) / 2, sz * (fromZ + toZ) / 2)
		wallpapered(Kit.block(parent, "InnerWall", size, at, Kit.PAPER, nil, true))
	end
	piece(Kit.INNER, DOOR_FROM, Kit.FLOOR_Y, top)
	piece(DOOR_TO, Kit.HALF, Kit.FLOOR_Y, top)
	piece(DOOR_FROM, DOOR_TO, Kit.FLOOR_Y + DOOR_TOP, top)

	local middle = sz * (DOOR_FROM + DOOR_TO) / 2
	for _, z in { DOOR_FROM, DOOR_TO } do
		local at = Vector3.new(x, Kit.FLOOR_Y + DOOR_TOP / 2, sz * z)
		Kit.block(parent, "DoorPost", Vector3.new(1.3, DOOR_TOP, 0.5), at, Kit.WOOD, WOOD)
	end
	local headAt = Vector3.new(x, Kit.FLOOR_Y + DOOR_TOP + 0.3, middle)
	Kit.block(parent, "DoorHead", Vector3.new(1.3, 0.6, DOOR_TO - DOOR_FROM + 1), headAt, Kit.WOOD, WOOD)

	-- hall side: the suit over the door, and a lamp for each seat inside
	local hall = Kit.wall(Vector3.new(x, 0, middle), Vector3.new(-sx, 0, 0))
	Kit.block(
		parent,
		"PlaqueBack",
		Vector3.new(3, 2.6, 0.2),
		Kit.place(hall, 0, DOOR_TOP + 2.4, 0.55),
		Kit.WOOD_DARK,
		WOOD
	)
	local plaque =
		Kit.block(parent, "Plaque", Vector3.new(2.5, 2.1, 0.22), Kit.place(hall, 0, DOOR_TOP + 2.4, 0.58), Kit.CREAM)
	Kit.paint(plaque, room.suit, room.ink, 0.85)
	local pips = Kit.group(parent, "DoorPips")
	for seat = 1, 4 do
		Kit.ball(pips, "Pip" .. seat, 0.42, Kit.place(hall, (seat - 2.5) * 0.8, DOOR_TOP + 0.3, 0.75), PIP_OFF)
	end
end

-- The wall with the wide opening onto the hall (it runs along x at z = sz * INNER).
local function windowWall(parent: Instance, room: Room)
	local sx, sz = room.sx, room.sz
	local z = sz * Kit.INNER
	local top = Kit.FLOOR_Y + Kit.HEIGHT
	local function piece(fromX: number, toX: number, fromY: number, toY: number)
		local size = Vector3.new(toX - fromX, toY - fromY, 1)
		local at = Vector3.new(sx * (fromX + toX) / 2, (fromY + toY) / 2, z)
		wallpapered(Kit.block(parent, "InnerWall", size, at, Kit.PAPER, nil, true))
	end
	piece(Kit.INNER, WINDOW_FROM, Kit.FLOOR_Y, top)
	piece(WINDOW_TO, Kit.HALF, Kit.FLOOR_Y, top)
	piece(WINDOW_FROM, WINDOW_TO, Kit.FLOOR_Y, Kit.FLOOR_Y + SILL)
	piece(WINDOW_FROM, WINDOW_TO, Kit.FLOOR_Y + WINDOW_HEAD, top)

	local width = WINDOW_TO - WINDOW_FROM
	local middle = sx * CENTRE
	local sillAt = Vector3.new(middle, Kit.FLOOR_Y + SILL + 0.15, z)
	Kit.block(parent, "WindowSill", Vector3.new(width + 0.8, 0.3, 1.6), sillAt, Kit.WOOD, WOOD)
	local headAt = Vector3.new(middle, Kit.FLOOR_Y + WINDOW_HEAD - 0.2, z)
	Kit.block(parent, "WindowHead", Vector3.new(width + 0.8, 0.4, 1.3), headAt, Kit.WOOD, WOOD)
	for _, x in { WINDOW_FROM, WINDOW_TO } do
		local at = Vector3.new(sx * x, Kit.FLOOR_Y + (WINDOW_HEAD + SILL) / 2, z)
		Kit.block(parent, "WindowPost", Vector3.new(0.5, WINDOW_HEAD - SILL, 1.3), at, Kit.WOOD, WOOD)
	end
end

-- Panelling on both sides of the room's walls: the room's colour inside, wood toward the hall.
local function panelling(parent: Instance, room: Room)
	local sx, sz = room.sx, room.sz
	local inner, half = Kit.INNER, Kit.HALF
	local intoX, intoZ = Vector3.new(-sx, 0, 0), Vector3.new(0, 0, -sz) -- from the outer walls into the room
	local function v(x: number, z: number): Vector3
		return Vector3.new(sx * x, 0, sz * z)
	end
	local thick = 0.5 -- half the inner walls' thickness
	-- outer walls
	Fittings.wainscot(parent, v(inner, half), v(half, half), intoZ, room.wall)
	Fittings.wainscot(parent, v(half, inner), v(half, half), intoX, room.wall)
	-- door wall, room side then hall side
	Fittings.wainscot(parent, v(inner + thick, DOOR_TO), v(inner + thick, half), -intoX, room.wall)
	Fittings.wainscot(parent, v(inner + thick, inner), v(inner + thick, DOOR_FROM), -intoX, room.wall)
	Fittings.wainscot(parent, v(inner - thick, DOOR_TO), v(inner - thick, half), intoX, Kit.WOOD)
	Fittings.wainscot(parent, v(inner - thick, inner), v(inner - thick, DOOR_FROM), intoX, Kit.WOOD)
	-- window wall, room side then hall side
	Fittings.wainscot(parent, v(inner, inner + thick), v(half, inner + thick), -intoZ, room.wall)
	Fittings.wainscot(parent, v(inner, inner - thick), v(half, inner - thick), intoZ, Kit.WOOD)
end

local function dress(parent: Instance, room: Room)
	local sx, sz = room.sx, room.sz
	local gold = Color3.fromRGB(150, 110, 48)
	-- far wall: two pictures between two lamps
	local far = Kit.wall(Vector3.new(sx * CENTRE, 0, sz * Kit.HALF), Vector3.new(0, 0, -sz))
	Fittings.picture(parent, far, -5, 8.7, room.suit, room.ink)
	Fittings.picture(parent, far, 5, 8.7, "3", gold)
	Fittings.sconce(parent, far, -11.5, 8.3)
	Fittings.sconce(parent, far, 11.5, 8.3)
	-- side wall: a sideboard under a wide picture
	local side = Kit.wall(Vector3.new(sx * Kit.HALF, 0, sz * CENTRE), Vector3.new(-sx, 0, 0))
	Fittings.sideboard(parent, side, 0)
	Fittings.picture(parent, side, 0, 9.1, "♠ ♥ ♦ ♣", Color3.fromRGB(90, 60, 44), 6.2, 2.6)
	Fittings.sconce(parent, side, -10, 8.3)
	Fittings.sconce(parent, side, 10, 8.3)
	Fittings.plant(parent, Vector3.new(sx * 39.2, Kit.FLOOR_Y, sz * 39.2))
	Fittings.rug(parent, Vector3.new(sx * CENTRE, 0, sz * CENTRE), 25, room.wall:Lerp(Color3.new(0, 0, 0), 0.25))
end

function Rooms.build(lobby: Instance, index: number, room: Room): Model
	local model = Kit.group(lobby, room.name .. "Room")
	model:SetAttribute("Table", index)
	doorWall(model, room)
	windowWall(model, room)
	panelling(model, room)
	dress(model, room)
	return model
end

return Rooms
