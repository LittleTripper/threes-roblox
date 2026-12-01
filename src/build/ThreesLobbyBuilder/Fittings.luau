--!strict
--[[
	Fittings — the things a room is dressed with: panelling, lamps, pictures,
	plants and furniture. Each takes a wall frame or a point and a parent.
]]

local Kit = require(script.Parent.Kit)

local Fittings = {}

local WOOD = Enum.Material.Wood
local METAL = Enum.Material.Metal
local NEON = Enum.Material.Neon

local PANELLING_DEPTH = 0.3 -- how far the panelling stands off its wall
local TRIM_DEPTH = 0.5 -- and its rail and skirting

-- Wood panelling with a rail and skirting along a run of wall. Where the `to` end runs
-- into another panelled wall in a corner, say `meets`: each board then stops against the
-- other wall's board instead of running through it (two boards of the same wood lying
-- through each other flicker).
function Fittings.wainscot(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	normal: Vector3,
	color: Color3,
	meets: boolean?
)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local frame = Kit.wall((from + to) / 2, normal)
	local h = Kit.WAINSCOT
	local toSide = math.sign(frame:PointToObjectSpace(to).X) -- which way along the wall `to` lies
	-- a board `deep` off the wall: its length, and where its middle is along the wall
	local function run(deep: number): (number, number)
		local cut = if meets then deep else 0
		return length - cut, -toSide * cut / 2
	end
	local panelLength, panelX = run(PANELLING_DEPTH)
	local trimLength, trimX = run(TRIM_DEPTH)
	Kit.block(
		parent,
		"Wainscot",
		Vector3.new(panelLength, h, PANELLING_DEPTH),
		Kit.place(frame, panelX, h / 2, PANELLING_DEPTH / 2),
		color
	)
	Kit.block(
		parent,
		"WallRail",
		Vector3.new(trimLength, 0.3, TRIM_DEPTH),
		Kit.place(frame, trimX, h + 0.15, TRIM_DEPTH / 2),
		Kit.WOOD,
		WOOD
	)
	Kit.block(
		parent,
		"Skirting",
		Vector3.new(trimLength, 0.5, TRIM_DEPTH),
		Kit.place(frame, trimX, 0.25, TRIM_DEPTH / 2),
		Kit.WOOD_DARK,
		WOOD
	)
	-- raised panels break the long run up; one every four studs or so
	local panels = math.max(1, math.floor(length / 4))
	local width = length / panels
	for i = 1, panels do
		local x = -length / 2 + (i - 0.5) * width
		local shade = color:Lerp(Color3.new(1, 1, 1), 0.06)
		Kit.block(
			parent,
			"Panel",
			Vector3.new(width - 0.9, h - 1.7, Kit.STEP * 2),
			Kit.place(frame, x, h / 2 + 0.1, 0.3),
			shade
		)
	end
end

-- A brass wall lamp with a glowing globe. `at` is the point on the wall.
function Fittings.sconce(parent: Instance, frame: CFrame, x: number, y: number)
	Kit.block(parent, "SconcePlate", Vector3.new(0.7, 1.5, 0.2), Kit.place(frame, x, y, 0.1), Kit.BRASS, METAL)
	Kit.block(parent, "SconceArm", Vector3.new(0.16, 0.16, 0.7), Kit.place(frame, x, y + 0.3, 0.4), Kit.BRASS, METAL)
	local shade = Kit.ball(parent, "SconceShade", 0.9, Kit.place(frame, x, y + 0.55, 0.85), Kit.GLOW, NEON)
	Kit.light(shade, 0.3, 12)
end

-- A framed picture: a glyph on cream, in a gilt and wood frame.
function Fittings.picture(
	parent: Instance,
	frame: CFrame,
	x: number,
	y: number,
	glyph: string,
	ink: Color3,
	width: number?,
	height: number?
): Part
	local w, h = width or 3.4, height or 4.4
	-- wood, gilt, canvas: each a step proud of the one behind
	local step = Kit.STEP
	Kit.block(
		parent,
		"Frame",
		Vector3.new(w + 0.6, h + 0.6, step * 2),
		Kit.place(frame, x, y, step),
		Kit.WOOD_DARK,
		WOOD
	)
	Kit.block(
		parent,
		"FrameGilt",
		Vector3.new(w + 0.3, h + 0.3, step * 3),
		Kit.place(frame, x, y, step * 1.5),
		Kit.BRASS,
		METAL
	)
	local canvas = Kit.block(parent, "Canvas", Vector3.new(w, h, step * 4), Kit.place(frame, x, y, step * 2), Kit.CREAM)
	Kit.paint(canvas, glyph, ink, 0.72)
	return canvas
end

-- A potted bush. `at` is the point on the floor.
function Fittings.plant(parent: Instance, at: Vector3)
	local clay = Color3.fromRGB(150, 84, 58)
	Kit.post(parent, "Pot", 1.7, 1.6, at + Vector3.new(0, 0.8, 0), clay)
	Kit.post(parent, "PotRim", 2, 0.3, at + Vector3.new(0, 1.6, 0), clay:Lerp(Color3.new(1, 1, 1), 0.1))
	Kit.block(parent, "Stem", Vector3.new(0.25, 2.4, 0.25), at + Vector3.new(0, 2.9, 0), Kit.WOOD, WOOD)
	Kit.ball(parent, "Leaves", 2.6, at + Vector3.new(0, 4.6, 0), Kit.LEAF)
	Kit.ball(parent, "Leaves", 1.9, at + Vector3.new(0.9, 3.7, 0.4), Kit.LEAF:Lerp(Color3.new(1, 1, 1), 0.08))
	Kit.ball(parent, "Leaves", 1.7, at + Vector3.new(-0.7, 3.9, -0.6), Kit.LEAF:Lerp(Color3.new(0, 0, 0), 0.15))
end

-- A lamp for a table top. `at` is where its base stands.
function Fittings.tableLamp(parent: Instance, at: CFrame)
	Kit.post(parent, "LampBase", 0.9, 0.25, at * CFrame.new(0, 0.12, 0), Kit.BRASS, METAL)
	Kit.block(parent, "LampStem", Vector3.new(0.16, 1.3, 0.16), at * CFrame.new(0, 0.85, 0), Kit.BRASS, METAL)
	local shade =
		Kit.post(parent, "LampShade", 1.7, 1.1, at * CFrame.new(0, 1.9, 0), Color3.fromRGB(226, 196, 150), NEON)
	shade.Transparency = 0.15
	Kit.light(shade, 0.45, 11)
end

-- A cabinet against the wall with a lamp and a few boxed decks on it.
function Fittings.sideboard(parent: Instance, frame: CFrame, x: number)
	local function at(dx: number, y: number, out: number): CFrame
		-- stood clear of the skirting board, not pushed into it
		return Kit.place(frame, x + dx, y, 1.5 + out)
	end
	Kit.block(parent, "Sideboard", Vector3.new(6.4, 3, 1.8), at(0, 1.9, 0), Kit.WOOD, WOOD, true)
	Kit.block(parent, "SideboardTop", Vector3.new(6.8, 0.22, 2.1), at(0, 3.5, 0), Kit.WOOD_DARK, WOOD)
	for _, dx in { -2.6, 2.6 } do
		for _, out in { -0.5, 0.5 } do
			Kit.block(parent, "SideboardLeg", Vector3.new(0.35, 0.45, 0.35), at(dx, 0.22, out), Kit.WOOD_DARK, WOOD)
		end
	end
	for _, dx in { -1.6, 1.6 } do
		Kit.block(parent, "SideboardDoor", Vector3.new(2.7, 2.3, Kit.STEP * 2), at(dx, 1.9, 0.9), Kit.WOOD_DARK, WOOD)
		Kit.ball(parent, "Knob", 0.22, at(dx - math.sign(dx) * 1.05, 1.9, 0.9 + Kit.STEP + 0.08), Kit.BRASS, METAL)
	end
	Fittings.tableLamp(parent, at(-2.1, 3.61, 0))
	local decks = {
		{ x = 1.7, y = 0.13, turn = 0.2, color = Color3.fromRGB(96, 24, 32) },
		{ x = 1.75, y = 0.39, turn = -0.12, color = Color3.fromRGB(34, 44, 84) },
		{ x = 2.8, y = 0.13, turn = 0.6, color = Kit.CREAM },
	}
	for _, deck in decks do
		local pose = at(deck.x, 3.61 + deck.y, 0.1) * CFrame.Angles(0, deck.turn, 0)
		Kit.block(parent, "DeckBox", Vector3.new(0.75, 0.26, 1.05), pose, deck.color)
	end
end

-- A round rug with a border. `at` is its centre on the floor.
function Fittings.rug(parent: Instance, at: Vector3, diameter: number, color: Color3)
	local y = Kit.FLOOR_Y
	local step = Kit.STEP
	Kit.post(
		parent,
		"RugBorder",
		diameter + 1,
		step,
		Vector3.new(at.X, y + step / 2, at.Z),
		Kit.BRASS:Lerp(color, 0.45),
		nil,
		true
	)
	local pile = Kit.post(parent, "Rug", diameter, step * 2, Vector3.new(at.X, y + step, at.Z), color, nil, true)
	Kit.texture(pile, Enum.Material.Carpet, Kit.CARPET)
end

-- An upholstered bench against the wall that two people can sit on.
function Fittings.bench(parent: Instance, frame: CFrame, x: number, width: number)
	local leather = Enum.Material.Leather
	Kit.block(
		parent,
		"BenchBase",
		Vector3.new(width + 0.2, 1.3, 2.3),
		Kit.place(frame, x, 0.65, 1.5),
		Kit.WOOD_DARK,
		WOOD,
		true
	)
	Kit.block(
		parent,
		"BenchSeat",
		Vector3.new(width, 0.5, 2.2),
		Kit.place(frame, x, 1.55, 1.5),
		Kit.WINE,
		leather,
		true
	)
	-- the back is a step narrower than the seat each side: the same leather, so level ends would flicker
	Kit.block(
		parent,
		"BenchBack",
		Vector3.new(width - Kit.STEP * 2, 2, 0.45), -- it stands on the seat, not in it
		Kit.place(frame, x, 2.8, 0.55),
		Kit.WINE,
		leather
	)
	for _, dx in { -width / 4, width / 4 } do
		Kit.seat(parent, Kit.place(frame, x + dx, 1.85, 1.6))
	end
end

-- A deep armchair. `at` is its centre on the floor; it faces along at's look direction.
function Fittings.armchair(parent: Instance, at: CFrame, color: Color3)
	local leather = Enum.Material.Leather
	local dark = color:Lerp(Color3.new(0, 0, 0), 0.25)
	Kit.block(parent, "ChairBase", Vector3.new(3.2, 1.1, 3), at * CFrame.new(0, 0.75, 0), dark, leather, true)
	Kit.block(parent, "ChairCushion", Vector3.new(2.1, 0.5, 2.4), at * CFrame.new(0, 1.5, -0.2), color, leather, true)
	Kit.block(
		parent,
		"ChairBack",
		Vector3.new(2.9, 3, 0.7),
		at * CFrame.new(0, 2.6, 1.3) * CFrame.Angles(-0.12, 0, 0),
		color,
		leather,
		true
	)
	for _, x in { -1.35, 1.35 } do
		Kit.block(parent, "ChairArm", Vector3.new(0.6, 1.2, 2.6), at * CFrame.new(x, 1.9, -0.05), dark, leather, true)
		Kit.post(
			parent,
			"ChairArmRoll",
			0.7,
			2.6,
			at * CFrame.new(x, 2.5, -0.05) * CFrame.Angles(0, math.pi / 2, math.pi / 2),
			color,
			leather
		)
	end
	for _, x in { -1.3, 1.3 } do
		for _, z in { -1.2, 1.2 } do
			Kit.block(parent, "ChairFoot", Vector3.new(0.3, 0.2, 0.3), at * CFrame.new(x, 0.1, z), Kit.WOOD_DARK, WOOD)
		end
	end
	Kit.seat(parent, at * CFrame.new(0, 1.8, -0.2))
end

-- A small round table. `at` is its centre on the floor; `width` is across its top.
function Fittings.sideTable(parent: Instance, at: CFrame, width: number?)
	Kit.post(parent, "SideTableTop", width or 2.2, 0.18, at * CFrame.new(0, 2.1, 0), Kit.WOOD_DARK, WOOD, true)
	Kit.post(parent, "SideTableStem", 0.3, 2, at * CFrame.new(0, 1, 0), Kit.WOOD, WOOD)
	Kit.post(parent, "SideTableFoot", 1.3, 0.15, at * CFrame.new(0, 0.08, 0), Kit.WOOD_DARK, WOOD)
end

local BOOKS = {
	Color3.fromRGB(96, 32, 40),
	Color3.fromRGB(36, 46, 88),
	Color3.fromRGB(34, 72, 48),
	Color3.fromRGB(150, 110, 48),
	Color3.fromRGB(70, 52, 60),
	Color3.fromRGB(196, 180, 150),
}

-- A tall bookcase against the wall, `width` studs wide. The same seed shelves the same books.
function Fittings.bookcase(parent: Instance, frame: CFrame, x: number, width: number, seed: number)
	local random = Random.new(seed)
	local height, depth = 9.6, 1.5
	Kit.block(
		parent,
		"BookcaseBack",
		Vector3.new(width - 0.3, height, 0.7), -- deep enough to cover the panelling; its edges end inside the sides
		Kit.place(frame, x, height / 2, 0.35),
		Kit.WOOD_DARK,
		WOOD
	)
	for _, side in { -1, 1 } do
		local at = Kit.place(frame, x + side * (width / 2 - 0.15), height / 2, depth / 2)
		Kit.block(parent, "BookcaseSide", Vector3.new(0.3, height, depth), at, Kit.WOOD, WOOD, true)
	end
	Kit.block(
		parent,
		"BookcaseCrown",
		Vector3.new(width + 0.5, 0.4, depth + 0.3),
		Kit.place(frame, x, height + 0.2, depth / 2),
		Kit.WOOD,
		WOOD
	)
	local shelves = 5
	for shelf = 0, shelves - 1 do
		-- the lowest shelf clears the skirting board that runs behind the case
		local y = 0.6 + shelf * (height - 0.6) / shelves
		Kit.block(
			parent,
			"Shelf",
			Vector3.new(width - 0.6, 0.2, depth - 0.1),
			Kit.place(frame, x, y, depth / 2),
			Kit.WOOD,
			WOOD
		)
		-- books, left to right, with the odd gap
		local cursor = -width / 2 + 0.45
		while cursor < width / 2 - 0.9 do
			local thick = random:NextNumber(0.22, 0.5)
			local tall = random:NextNumber(1.1, 1.55)
			if random:NextNumber() < 0.14 then
				cursor += random:NextNumber(0.5, 1.1)
			else
				local color = BOOKS[random:NextInteger(1, #BOOKS)]
				local at = Kit.place(frame, x + cursor + thick / 2, y + 0.1 + tall / 2, depth / 2 + 0.1)
				Kit.block(parent, "Book", Vector3.new(thick, tall, 1), at, color)
				cursor += thick + 0.03
			end
		end
	end
end

return Fittings
