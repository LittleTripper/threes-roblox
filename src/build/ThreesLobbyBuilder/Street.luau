--!strict
--[[
	Street — what the square is made of outdoors: house fronts, street lamps,
	trees, the fountain and the gate.

	House fronts are only fronts. Each is a solid block with a face built on it;
	nobody goes inside, so nothing is spent on what cannot be seen. A "street
	frame" is a CFrame on the edge of the square at ground level, looking into
	the square: Kit.place(frame, x, y, out) is x along the street, y up, and
	`out` studs toward the square (negative is behind the front).
]]

local Kit = require(script.Parent.Kit)

local Street = {}

local WOOD = Enum.Material.Wood
local METAL = Enum.Material.Metal
local NEON = Enum.Material.Neon
local WINDOW_GLOW = Color3.fromRGB(176, 112, 54) -- neon: kept dim so windows glow without glaring
local CURTAIN = Color3.fromRGB(96, 40, 36)
local WATER = Color3.fromRGB(70, 150, 190)
local DEPTH = 8 -- how far a house front reaches back from the square
local LEAST_FOOTING = 1 -- studs: a shorter length of footing beside a door is left out

export type Front = {
	width: number,
	height: number,
	color: Color3,
	material: Enum.Material?,
	sign: string?, -- a shop sign over the door
	awning: Color3?, -- a striped awning over the shop window
	roof: Color3?,
}

local ARCH_WINDOW = Vector2.new(2.6, 3.7) -- the opening the modelled window was made for
local AWNING_REACH = 3 -- how far an awning comes out from the wall, unless told
local AWNING_DROP = 3 -- how much taller than modelled an awning is drawn, unless told

-- A window: a lit or dark pane set back behind a frame with a cross bar. `x`, `y` is its
-- centre on the wall. From the wall outwards, one Kit.STEP apart: pane, curtains, frame.
-- `arched` asks for the modelled round-topped window, if the place has it.
function Street.window(
	parent: Instance,
	frame: CFrame,
	x: number,
	y: number,
	width: number,
	height: number,
	lit: boolean,
	arched: boolean?
)
	local trim = Color3.fromRGB(44, 34, 30)
	local step = Kit.STEP
	if arched and Kit.has("WindowArch") then
		-- The modelled window: an arched pane in an arched frame with its bars and sill.
		-- It was modelled for an opening 2.6 wide and 3.7 tall and is stretched to this one.
		local sx, sy = width / ARCH_WINDOW.X, height / ARCH_WINDOW.Y
		local pane = Kit.mesh(
			parent,
			"WindowPane",
			Kit.place(frame, x, y, 0.075),
			Vector3.new(2.6 * sx, 3.7 * sy, 0.15),
			if lit then WINDOW_GLOW else Kit.NIGHT,
			if lit then NEON else Enum.Material.Glass
		)
		if pane then
			pane.Reflectance = if lit then 0 else 0.15
		end
		Kit.mesh(
			parent,
			"WindowArch",
			Kit.place(frame, x, y + 0.04 * sy, 0.35),
			Vector3.new(3.5 * sx, 4.22 * sy, 0.7),
			trim,
			WOOD
		)
		return
	end
	-- a slab whose front face stands `out` from the wall and whose back is buried in it
	local function layer(
		name: string,
		w: number,
		h: number,
		dx: number,
		dy: number,
		out: number,
		color: Color3,
		material: Enum.Material?
	): Part
		return Kit.block(
			parent,
			name,
			Vector3.new(w, h, out + 0.2),
			Kit.place(frame, x + dx, y + dy, (out - 0.2) / 2),
			color,
			material
		)
	end
	local pane = layer(
		"WindowPane",
		width,
		height,
		0,
		0,
		step,
		if lit then WINDOW_GLOW else Kit.NIGHT,
		if lit then NEON else Enum.Material.Glass
	)
	pane.Reflectance = if lit then 0 else 0.15
	if lit then
		-- drawn-back curtains, so a lit window is a room and not an orange square
		for _, side in { -1, 1 } do
			layer("Curtain", width * 0.2, height, side * width * 0.4, 0, step * 2, CURTAIN, Enum.Material.Fabric)
		end
	end
	-- the frame is four bars round the pane, not a board behind it, so the pane sits in a recess
	local rail, front = 0.3, step * 3
	layer("WindowFrame", width + rail * 2, rail, 0, height / 2 + rail / 2, front, trim, WOOD)
	layer("WindowFrame", width + rail * 2, rail, 0, -height / 2 - rail / 2, front, trim, WOOD)
	for _, side in { -1, 1 } do
		layer("WindowFrame", rail, height, side * (width / 2 + rail / 2), 0, front, trim, WOOD)
	end
	-- the upright bar is in two pieces so it never shares a face with the cross bar
	local barY = height * 0.12
	layer("WindowBar", width, 0.16, 0, barY, front, trim, WOOD)
	local above, below = height / 2 - barY - 0.08, height / 2 + barY - 0.08
	layer("WindowBar", 0.16, above, 0, barY + 0.08 + above / 2, front, trim, WOOD)
	layer("WindowBar", 0.16, below, 0, barY - 0.08 - below / 2, front, trim, WOOD)
	Kit.block(
		parent,
		"WindowSill",
		Vector3.new(width + 0.9, 0.22, 0.9),
		Kit.place(frame, x, y - height / 2 - rail - 0.11, 0.35),
		Kit.STONE
	)
end

-- A striped awning over a shop window: `color` and cream by turns. `x` is its middle,
-- `top` the height where the cloth meets the wall, `span` its width along the wall.
function Street.awning(
	parent: Instance,
	frame: CFrame,
	x: number,
	top: number,
	span: number,
	color: Color3,
	reach: number?,
	drop: number?
)
	local deep, tall = reach or AWNING_REACH, drop or AWNING_DROP
	if Kit.has("AwningA") and Kit.has("AwningB") then
		-- The modelled awning: sloping cloth with a scalloped edge, in two meshes of
		-- alternate stripes. Each was modelled one stud wide and deep, 0.68 tall, and
		-- fills seven eighths of the span, set off to its own side.
		local size = Vector3.new(0.875 * span, 0.68 * tall, deep)
		local y, out = top - 0.34 * tall, deep / 2
		Kit.mesh(parent, "AwningA", Kit.place(frame, x + 0.0625 * span, y, out), size, color, Enum.Material.Fabric)
		Kit.mesh(parent, "AwningB", Kit.place(frame, x - 0.0625 * span, y, out), size, Kit.CREAM, Enum.Material.Fabric)
		return
	end
	-- strips side by side, never one cloth laid on another
	local strips = math.floor(span / 2) * 2 + 1
	local slope = math.atan2(0.68 * tall, deep)
	for i = 1, strips do
		local sx = x - span / 2 + (i - 0.5) * (span / strips)
		local stripAt = Kit.place(frame, sx, top - 0.34 * tall, deep / 2) * CFrame.Angles(-slope, 0, 0)
		Kit.block(
			parent,
			"Awning",
			Vector3.new(span / strips, 0.2, deep),
			stripAt,
			if i % 2 == 1 then color else Kit.CREAM,
			Enum.Material.Fabric
		)
	end
end

-- A window box of flowers. `y` is the height of its top edge.
function Street.flowerBox(parent: Instance, frame: CFrame, x: number, y: number, width: number, random: Random)
	Kit.block(
		parent,
		"FlowerBox",
		Vector3.new(width, 0.7, 0.9),
		Kit.place(frame, x, y - 0.35, 0.75),
		Kit.WOOD_DARK,
		WOOD
	)
	local petals = { Color3.fromRGB(196, 70, 80), Color3.fromRGB(226, 184, 84), Color3.fromRGB(214, 150, 190) }
	local clumps = math.max(2, math.floor(width / 1.6))
	for i = 1, clumps do
		local cx = x - width / 2 + (i - 0.5) * width / clumps
		Kit.ball(parent, "Leaves", 1.1, Kit.place(frame, cx, y + 0.15, 0.75), Kit.LEAF)
		Kit.dot(
			parent,
			"Flowers",
			0.55,
			Kit.place(frame, cx + 0.2, y + 0.6, 0.9),
			petals[random:NextInteger(1, #petals)]
		)
	end
end

-- A string of small lights sagging between two points.
function Street.stringLights(parent: Instance, from: Vector3, to: Vector3, sag: number, count: number)
	for i = 0, count do
		local t = i / count
		local at = from:Lerp(to, t) - Vector3.new(0, math.sin(t * math.pi) * sag, 0)
		Kit.dot(parent, "StringLight", 0.45, at, if i % 2 == 0 then Kit.GLOW else Color3.fromRGB(240, 170, 100), NEON)
	end
end

-- A board with gold lettering. `at` is its centre on the wall.
function Street.sign(
	parent: Instance,
	frame: CFrame,
	x: number,
	y: number,
	width: number,
	height: number,
	text: string
): Part
	-- a brass edge with the board standing one step proud of it
	Kit.block(
		parent,
		"SignTrim",
		Vector3.new(width + 0.4, height + 0.4, 0.3),
		Kit.place(frame, x, y, 0.15),
		Kit.BRASS,
		METAL
	)
	local board = Kit.block(
		parent,
		"Sign",
		Vector3.new(width, height, 0.3 + Kit.STEP),
		Kit.place(frame, x, y, (0.3 + Kit.STEP) / 2),
		Color3.fromRGB(46, 16, 22)
	)
	local label = Kit.paint(board, text, Color3.fromRGB(232, 196, 110), 0.84)
	local gui = label:FindFirstAncestorOfClass("SurfaceGui")
	if gui then
		gui.LightInfluence = 0.25 -- signs stay readable at night
	end
	return board
end

-- A row of small bulbs along a line on a wall, like a theatre front.
function Street.bulbs(
	parent: Instance,
	frame: CFrame,
	fromX: number,
	toX: number,
	y: number,
	out: number,
	count: number
)
	for i = 0, count - 1 do
		local x = fromX + (toX - fromX) * i / (count - 1)
		Kit.dot(parent, "Bulb", 0.4, Kit.place(frame, x, y, out), Kit.GLOW, NEON)
	end
end

-- One house front, `spec.width` wide, centred at x along the street. The same seed lights the same windows.
function Street.front(parent: Instance, frame: CFrame, x: number, spec: Front, seed: number)
	local random = Random.new(seed)
	local w, h = spec.width, spec.height
	local model = Kit.group(parent, "Front")
	local material = spec.material or Enum.Material.Plaster
	Kit.block(
		model,
		"Body",
		Vector3.new(w, h, DEPTH),
		Kit.place(frame, x, h / 2, -DEPTH / 2),
		spec.color,
		material,
		true
	)
	Kit.block(
		model,
		"Cornice",
		Vector3.new(w - Kit.STEP * 2, 0.6, 1.2), -- short of the neighbours, so no two cornices meet
		Kit.place(frame, x, h - 0.1, 0.3),
		spec.color:Lerp(Color3.new(1, 1, 1), 0.18)
	)
	for _, side in { -1, 1 } do
		local corner = Kit.place(frame, x + side * (w / 2 - 0.3 - Kit.STEP * 2), h / 2, 0.08)
		Kit.block(model, "Quoin", Vector3.new(0.6, h, 0.2), corner, spec.color:Lerp(Color3.new(0, 0, 0), 0.2), material)
	end
	-- a tiled roof sloping up and away from the square
	local roofHeight = 3 + random:NextNumber() * 2.5
	local roofColor = spec.roof or Color3.fromRGB(52, 40, 44)
	local roofAt = Kit.place(frame, x, h + roofHeight / 2, -DEPTH / 2 + 0.4)
	-- The roof overhangs the street but not the neighbours: an eave that reached sideways
	-- would cut into the wall of a taller house next door.
	-- (one step narrower than the cornice below it, so their ends do not share a plane)
	local roofSize = Vector3.new(w - Kit.STEP * 4, roofHeight, DEPTH + 1.6)
	Kit.wedge(model, "Roof", roofSize, roofAt, roofColor, Enum.Material.Slate)
	if random:NextNumber() < 0.6 then
		local chimneyAt = Kit.place(frame, x + (random:NextNumber() - 0.5) * w * 0.6, h + roofHeight, -DEPTH + 1.5)
		Kit.block(
			model,
			"Chimney",
			Vector3.new(1.6, 3.2, 1.6),
			chimneyAt,
			Color3.fromRGB(84, 50, 44),
			Enum.Material.Brick
		)
	end

	-- ground floor: a door on one side and a shop window beside it
	local doorSide = if random:NextNumber() < 0.5 then -1 else 1
	local doorX = x + doorSide * (w / 2 - 2.6)
	-- the door is set back one step behind its frame; the stone footing stops either side of it
	local doorColor = spec.awning or Kit.WOOD
	local trim = Color3.fromRGB(44, 34, 30)
	local doorShade = doorColor:Lerp(Color3.new(0, 0, 0), 0.35)
	if Kit.has("DoorArch") then
		-- the modelled door: a round-topped leaf in a round-topped surround
		Kit.mesh(model, "DoorLeaf", Kit.place(frame, doorX, 3.25, 0.075), nil, doorShade, WOOD)
		Kit.mesh(model, "DoorArch", Kit.place(frame, doorX, 3.45, 0.25), nil, trim, WOOD)
	else
		Kit.block(
			model,
			"Door",
			Vector3.new(3, 6.4, 0.2 + Kit.STEP),
			Kit.place(frame, doorX, 3.2, (Kit.STEP - 0.2) / 2),
			doorShade,
			WOOD
		)
		local frameOut = Kit.STEP * 3
		for _, jamb in { -1, 1 } do
			Kit.block(
				model,
				"DoorFrame",
				Vector3.new(0.3, 6.4, 0.2 + frameOut),
				Kit.place(frame, doorX + jamb * 1.65, 3.2, (frameOut - 0.2) / 2),
				trim,
				WOOD
			)
		end
		Kit.block(
			model,
			"DoorFrame",
			Vector3.new(3.6, 0.4, 0.2 + frameOut),
			Kit.place(frame, doorX, 6.6, (frameOut - 0.2) / 2),
			trim,
			WOOD
		)
	end
	Kit.ball(model, "DoorKnob", 0.3, Kit.place(frame, doorX - doorSide * 1.05, 3.1, Kit.STEP + 0.12), Kit.BRASS, METAL)
	local footingOut = 0.35
	for _, piece in { { x - w / 2 + Kit.STEP, doorX - 2.05 }, { doorX + 2.05, x + w / 2 - Kit.STEP } } do
		local from, to = piece[1], piece[2]
		if to - from > LEAST_FOOTING then
			Kit.block(
				model,
				"Footing",
				Vector3.new(to - from, 1.2, 0.2 + footingOut),
				Kit.place(frame, (from + to) / 2, 0.6, (footingOut - 0.2) / 2),
				Kit.STONE_DARK,
				Enum.Material.Slate
			)
		end
	end
	local shopWidth = w - 7.5
	local shopX = x - doorSide * 2.2
	Street.window(model, frame, shopX, 4.1, shopWidth, 4.4, random:NextNumber() < 0.75)
	if spec.awning then
		Street.awning(model, frame, shopX, 8.3, shopWidth + 1.2, spec.awning)
	end
	if spec.sign then
		Street.sign(model, frame, x, 9.4, math.min(w - 3, 11), 1.5, spec.sign)
	end
	if spec.awning or random:NextNumber() < 0.5 then
		Street.flowerBox(model, frame, shopX, 1.3, math.min(shopWidth, 7), random)
	end
	-- upper floors
	local columns = math.max(2, math.floor(w / 5.5))
	local floorY = 13.4
	while floorY + 2.6 < h do
		for column = 1, columns do
			local wx = x - w / 2 + (column - 0.5) * (w / columns)
			Street.window(model, frame, wx, floorY, 2.6, 3.6, random:NextNumber() < 0.45, true)
		end
		floorY += 6
	end
end

-- A run of house fronts side by side, starting at `fromX`.
function Street.row(parent: Instance, frame: CFrame, fromX: number, fronts: { Front }, seed: number)
	local cursor = fromX
	for i, spec in ipairs(fronts) do
		Street.front(parent, frame, cursor + spec.width / 2, spec, seed * 31 + i)
		cursor += spec.width
	end
end

-- An iron street lamp. `at` is the point on the ground.
function Street.lamp(parent: Instance, at: Vector3, brightness: number?)
	local model = Kit.group(parent, "StreetLamp")
	Kit.post(model, "LampFoot", 1.3, 0.8, at + Vector3.new(0, 0.4, 0), Kit.IRON, METAL, true)
	Kit.post(model, "LampPole", 0.4, 11, at + Vector3.new(0, 6.2, 0), Kit.IRON, METAL)
	Kit.block(model, "LampCap", Vector3.new(1.7, 0.25, 1.7), at + Vector3.new(0, 13.2, 0), Kit.IRON, METAL)
	local globe = Kit.block(
		model,
		"LampGlass",
		Vector3.new(1.1, 1.5, 1.1),
		at + Vector3.new(0, 12.3, 0),
		Color3.fromRGB(240, 180, 110),
		NEON
	)
	Kit.light(globe, brightness or 1.1, 34, Color3.fromRGB(255, 208, 150))
end

-- A round-topped tree in a stone planter. `at` is the point on the ground.
function Street.tree(parent: Instance, at: Vector3, seed: number)
	local random = Random.new(seed)
	local model = Kit.group(parent, "Tree")
	Kit.post(model, "Planter", 5.2, 1.3, at + Vector3.new(0, 0.65, 0), Kit.STONE, Enum.Material.Slate, true)
	Kit.post(model, "PlanterSoil", 4.4, 0.3, at + Vector3.new(0, 1.3, 0), Color3.fromRGB(46, 34, 28))
	Kit.post(model, "Trunk", 0.9, 7, at + Vector3.new(0, 4.6, 0), Color3.fromRGB(62, 44, 34), WOOD, true)
	local greens = { Color3.fromRGB(38, 84, 58), Color3.fromRGB(48, 100, 66), Color3.fromRGB(30, 70, 52) }
	Kit.ball(model, "Leaves", 7.5, at + Vector3.new(0, 10.5, 0), greens[1])
	for i = 1, 4 do
		local angle = i * math.pi / 2 + random:NextNumber()
		local offset = Vector3.new(math.cos(angle) * 2.8, 8.6 + random:NextNumber() * 2.4, math.sin(angle) * 2.8)
		Kit.ball(model, "Leaves", 4.6 + random:NextNumber() * 1.4, at + offset, greens[1 + i % 3])
	end
end

-- The fountain in the middle of the square. `at` is its centre on the ground.
function Street.fountain(parent: Instance, at: Vector3): Model
	local model = Kit.group(parent, "Fountain")
	local stone = Enum.Material.Slate
	Kit.post(model, "Step", 17, 0.75, at + Vector3.new(0, 0.375, 0), Kit.STONE_DARK, stone, true)
	Kit.post(model, "Basin", 14, 1.6, at + Vector3.new(0, 1.3, 0), Kit.STONE, stone, true)
	-- the rim, as a ring of coping stones
	local stones = 20
	local rimMiddle, stoneDepth = 6.6, 1.1
	-- each stone is as wide as the ring is round at its inner edge: they touch there and
	-- open into joints toward the outside, and no two lie through each other
	local stoneWidth = 2 * (rimMiddle - stoneDepth / 2) * math.tan(math.pi / stones)
	for i = 1, stones do
		local turn = CFrame.new(at) * CFrame.Angles(0, i * 2 * math.pi / stones, 0)
		Kit.block(
			model,
			"Coping",
			Vector3.new(stoneWidth, 0.5, stoneDepth),
			turn * CFrame.new(0, 2.3, rimMiddle),
			Kit.STONE:Lerp(Color3.new(1, 1, 1), 0.08),
			stone
		)
	end
	local water = Kit.post(model, "Water", 12.4, 0.2, at + Vector3.new(0, 2.15, 0), WATER, Enum.Material.Glass)
	water.Transparency = 0.25
	water.Reflectance = 0.25
	Kit.light(water, 0.9, 16, Color3.fromRGB(110, 190, 230))
	-- two bowls on a stem
	Kit.post(model, "Stem", 1.6, 4.2, at + Vector3.new(0, 4.2, 0), Kit.STONE, stone)
	Kit.post(model, "Bowl", 6.4, 0.5, at + Vector3.new(0, 6.3, 0), Kit.STONE, stone)
	local upperWater = Kit.post(model, "Water", 5.6, 0.2, at + Vector3.new(0, 6.65, 0), WATER, Enum.Material.Glass)
	upperWater.Transparency = 0.25
	Kit.post(model, "Stem", 0.9, 2.6, at + Vector3.new(0, 7.8, 0), Kit.STONE, stone)
	Kit.post(model, "Bowl", 3, 0.4, at + Vector3.new(0, 9.1, 0), Kit.STONE, stone)
	Kit.ball(model, "Finial", 0.9, at + Vector3.new(0, 9.8, 0), Kit.BRASS, METAL)

	local function spray(name: string, from: Vector3, speed: number, spread: number, rate: number, life: number)
		local source = Kit.block(model, name, Vector3.new(0.4, 0.2, 0.4), from, WATER)
		source.Transparency = 1
		local drops = Instance.new("ParticleEmitter")
		drops.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		drops.Color = ColorSequence.new(Color3.fromRGB(214, 240, 255), Color3.fromRGB(120, 190, 230))
		drops.LightEmission = 0.5
		drops.Size = NumberSequence.new(0.35, 0.12)
		drops.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.8, 0.4),
			NumberSequenceKeypoint.new(1, 1),
		})
		drops.Lifetime = NumberRange.new(life * 0.8, life)
		drops.Rate = rate
		drops.Speed = NumberRange.new(speed * 0.85, speed)
		drops.SpreadAngle = Vector2.new(spread, spread)
		drops.Acceleration = Vector3.new(0, -22, 0)
		drops.EmissionDirection = Enum.NormalId.Top
		drops.Parent = source
	end
	spray("Jet", at + Vector3.new(0, 10.2, 0), 9, 14, 40, 1.1)
	spray("Overflow", at + Vector3.new(0, 6.5, 0), 5, 75, 30, 0.9)
	return model
end

-- The three numbers with a rule of their own, as on the cards themselves.
local HOUSE_RULES = {
	{ rank = "2", word = "ANY", color = Color3.fromRGB(58, 150, 150) },
	{ rank = "7", word = "LOWER", color = Color3.fromRGB(58, 150, 150) },
	{ rank = "10", word = "CLEAR", color = Color3.fromRGB(214, 110, 44) },
}

-- A lit notice board on two posts showing the house rules as three big cards.
-- `frame` is a street frame at its foot; the board faces the way the frame looks.
function Street.rulesBoard(parent: Instance, frame: CFrame)
	local model = Kit.group(parent, "RulesBoard")
	for _, side in { -1, 1 } do
		Kit.block(
			model,
			"BoardPost",
			Vector3.new(0.5, 8.4, 0.5),
			Kit.place(frame, side * 5.6, 4.2, 0),
			Kit.WOOD_DARK,
			WOOD,
			true
		)
	end
	Kit.block(model, "Board", Vector3.new(10.7, 5.6, 0.3), Kit.place(frame, 0, 5.4, 0), Kit.WOOD, WOOD, true)
	Kit.block(model, "BoardRoof", Vector3.new(12.6, 0.3, 1.6), Kit.place(frame, 0, 8.5, 0.3), Kit.WOOD_DARK, WOOD)
	for i, rule in HOUSE_RULES do
		local x = (2 - i) * 3.6 -- read left to right from in front: 2, 7, 10
		local card = Kit.block(model, "RuleCard", Vector3.new(2.8, 3.6, 0.2), Kit.place(frame, x, 5.9, 0.25), Kit.CREAM)
		Kit.paint(card, rule.rank, Color3.fromRGB(38, 34, 40), 0.7)
		local tag = Kit.block(model, "RuleTag", Vector3.new(2.8, 0.8, 0.2), Kit.place(frame, x, 3.5, 0.25), rule.color)
		local word = Kit.paint(tag, rule.word, Color3.fromRGB(20, 18, 20), 0.78)
		word.Font = Enum.Font.GothamBold
		for _, label in { card, tag } do
			local gui = label:FindFirstChildOfClass("SurfaceGui")
			if gui then
				gui.LightInfluence = 0.3 -- readable at night
			end
		end
	end
	local lamp = Kit.block(model, "BoardLamp", Vector3.new(8, 0.2, 0.3), Kit.place(frame, 0, 8.2, 0.9), Kit.GLOW, NEON)
	Kit.light(lamp, 0.8, 12)
end

-- The way in: two stone piers, a beam with the square's name, and iron bars across.
function Street.gate(parent: Instance, frame: CFrame, width: number)
	local model = Kit.group(parent, "Gate")
	local stone = Enum.Material.Slate
	for _, side in { -1, 1 } do
		local pier = Kit.place(frame, side * (width / 2 - 1.5), 7, -1.5)
		Kit.block(model, "GatePier", Vector3.new(3, 14, 3), pier, Kit.STONE, stone, true)
		-- a step proud of the pier all round: any wider and it sits in the house beside the gate
		local cap = 3 + Kit.STEP * 2
		Kit.block(model, "GatePierCap", Vector3.new(cap, 0.6, cap), pier * CFrame.new(0, 7.3, 0), Kit.STONE_DARK, stone)
		local lantern =
			Kit.block(model, "GateLantern", Vector3.new(1, 1.4, 1), pier * CFrame.new(0, 8.4, 0), Kit.GLOW, NEON)
		Kit.light(lantern, 0.8, 24, Color3.fromRGB(255, 208, 150))
	end
	Kit.block(
		model,
		"GateBeam",
		Vector3.new(width - 5.4, 2.2, 1.4),
		Kit.place(frame, 0, 12.6, -1.5),
		Kit.STONE_DARK,
		stone
	)
	Street.sign(model, Kit.place(frame, 0, 0, -0.8), 0, 12.6, width - 7.5, 1.5, "THREES SQUARE") -- on the beam's face
	-- iron bars: the square is closed for the night
	local bars = math.floor((width - 6) / 1.1)
	for i = 0, bars do
		local x = -(width - 6.6) / 2 + i * (width - 6.6) / bars -- clear of the piers
		Kit.block(model, "GateBar", Vector3.new(0.2, 10, 0.2), Kit.place(frame, x, 5, -1.5), Kit.IRON, METAL)
	end
	-- the rail stands a step proud of the bars it ties together
	Kit.block(
		model,
		"GateRail",
		Vector3.new(width - 6, 0.3, 0.2 + Kit.STEP * 2),
		Kit.place(frame, 0, 9.6, -1.5),
		Kit.IRON,
		METAL
	)
	local stop =
		Kit.block(model, "GateStop", Vector3.new(width - 6, 14, 0.6), Kit.place(frame, 0, 7, -1.5), Kit.IRON, nil, true)
	stop.Transparency = 1
	stop.CastShadow = false
end

return Street
