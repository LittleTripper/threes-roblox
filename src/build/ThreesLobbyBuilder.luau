-- Builds the card club: a small hall with four private card rooms, one per
-- table. Run from Studio (edit mode):  require(game.ServerStorage.ThreesLobbyBuilder)()
-- Nothing runs this in a live game; the built model in Workspace is what ships.
--
-- Style brief (see the project's style reference): real-room proportions, low
-- ceiling, two-tone walls with a wood rail, warm motivated light, a few props
-- that are made with care. Each room has its own suit and wall colour.

local HALF = 42 -- outer walls at +-42
local INNER = 12 -- rooms start 12 studs from the middle
local HEIGHT = 14 -- ceiling
local FLOOR_Y = 0.3
local WAINSCOT = 4.6

local WOOD = Color3.fromRGB(64, 40, 28)
local WOOD_DARK = Color3.fromRGB(44, 28, 20)
local PLASTER = Color3.fromRGB(128, 118, 102)
local BRASS = Color3.fromRGB(184, 146, 74)
local CREAM = Color3.fromRGB(236, 226, 204)
local GLOW = Color3.fromRGB(255, 226, 190)

local ROOMS = {
	{
		sx = -1,
		sz = -1,
		suit = "♠",
		name = "Spades",
		wall = Color3.fromRGB(30, 62, 62),
		ink = Color3.fromRGB(38, 34, 40),
	},
	{
		sx = 1,
		sz = -1,
		suit = "♥",
		name = "Hearts",
		wall = Color3.fromRGB(96, 32, 40),
		ink = Color3.fromRGB(176, 44, 48),
	},
	{
		sx = -1,
		sz = 1,
		suit = "♦",
		name = "Diamonds",
		wall = Color3.fromRGB(36, 46, 88),
		ink = Color3.fromRGB(176, 44, 48),
	},
	{
		sx = 1,
		sz = 1,
		suit = "♣",
		name = "Clubs",
		wall = Color3.fromRGB(34, 72, 48),
		ink = Color3.fromRGB(38, 34, 40),
	},
}

return function()
	local old = workspace:FindFirstChild("ThreesLobby")
	if old then
		old:Destroy()
	end
	local lobby = Instance.new("Model")
	lobby.Name = "ThreesLobby"
	local count = 0

	local function part(name, size, cf, color, material, parent, solid)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = typeof(cf) == "Vector3" and CFrame.new(cf) or cf
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = solid == true
		p.CanTouch = false
		p.CanQuery = solid == true
		p.CastShadow = solid == true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = parent or lobby
		count += 1
		return p
	end
	local function shaped(shape, ...)
		local p = part(...)
		p.Shape = shape
		return p
	end
	local function light(parent, brightness, range, color)
		local l = Instance.new("PointLight")
		l.Brightness = brightness
		l.Range = range
		l.Color = color or GLOW
		l.Shadows = false
		l.Parent = parent
		return l
	end
	-- text painted on the front face of a part
	local function paint(p, text, color, font, scale)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 1
		gui.Parent = p
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromScale(scale or 0.8, scale or 0.8)
		label.Text = text
		label.TextColor3 = color
		label.TextScaled = true
		label.FontFace = font or Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
		label.Parent = gui
		return gui
	end
	-- a part standing against a wall: `at` is the point on the wall, `normal` points into the room
	local function onWall(name, size, at, normal, out, color, material, parent)
		return part(
			name,
			size,
			CFrame.lookAt(at + normal * (out or 0), at + normal * ((out or 0) + 1)),
			color,
			material,
			parent
		)
	end

	-- shell
	part(
		"Floor",
		Vector3.new(HALF * 2, 0.3, HALF * 2),
		Vector3.new(0, 0.15, 0),
		Color3.fromRGB(62, 44, 32),
		Enum.Material.WoodPlanks,
		lobby,
		true
	)
	part(
		"Ceiling",
		Vector3.new(HALF * 2, 0.5, HALF * 2),
		Vector3.new(0, HEIGHT + 0.25, 0),
		Color3.fromRGB(58, 50, 44),
		Enum.Material.SmoothPlastic,
		lobby,
		true
	)
	for _, w in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
		local along = w[1] == 0
		part(
			"OuterWall",
			along and Vector3.new(HALF * 2 + 2, HEIGHT, 1) or Vector3.new(1, HEIGHT, HALF * 2 + 2),
			Vector3.new(w[1] * (HALF + 0.5), HEIGHT / 2 + FLOOR_Y, w[2] * (HALF + 0.5)),
			PLASTER,
			Enum.Material.SmoothPlastic,
			lobby,
			true
		)
	end
	-- ceiling beams give the low ceiling some shape
	for _, x in ipairs({ -27, 27 }) do
		part("Beam", Vector3.new(1.2, 0.8, HALF * 2), Vector3.new(x, HEIGHT - 0.4, 0), WOOD_DARK, Enum.Material.Wood)
		part("Beam", Vector3.new(HALF * 2, 0.8, 1.2), Vector3.new(0, HEIGHT - 0.4, x), WOOD_DARK, Enum.Material.Wood)
	end

	-- wood panelling with a rail, on a run of wall
	local function wainscot(from, to, normal, color, parent)
		local mid = (from + to) / 2
		local length = (to - from).Magnitude
		if length < 0.5 then
			return
		end
		local cf = CFrame.lookAt(mid + normal * 0.15, mid + normal * 1.15)
		part(
			"Wainscot",
			Vector3.new(length, WAINSCOT, 0.3),
			cf * CFrame.new(0, FLOOR_Y + WAINSCOT / 2, 0),
			color,
			Enum.Material.SmoothPlastic,
			parent
		)
		part(
			"WallRail",
			Vector3.new(length, 0.3, 0.5),
			cf * CFrame.new(0, FLOOR_Y + WAINSCOT + 0.15, -0.1),
			WOOD,
			Enum.Material.Wood,
			parent
		)
		part(
			"Skirting",
			Vector3.new(length, 0.5, 0.42),
			cf * CFrame.new(0, FLOOR_Y + 0.25, -0.06),
			WOOD_DARK,
			Enum.Material.Wood,
			parent
		)
	end

	local function sconce(at, normal, parent)
		onWall("SconcePlate", Vector3.new(0.7, 1.5, 0.2), at, normal, 0.1, BRASS, Enum.Material.Metal, parent)
		onWall(
			"SconceArm",
			Vector3.new(0.16, 0.16, 0.7),
			at + Vector3.new(0, 0.3, 0),
			normal,
			0.4,
			BRASS,
			Enum.Material.Metal,
			parent
		)
		local shade = shaped(
			Enum.PartType.Ball,
			"SconceShade",
			Vector3.new(0.9, 0.9, 0.9),
			at + normal * 0.85 + Vector3.new(0, 0.55, 0),
			GLOW,
			Enum.Material.Neon,
			parent
		)
		light(shade, 0.3, 12)
	end

	local function picture(at, normal, glyph, ink, parent, w, h)
		w, h = w or 3.4, h or 4.4
		onWall("Frame", Vector3.new(w + 0.6, h + 0.6, 0.24), at, normal, 0.12, WOOD_DARK, Enum.Material.Wood, parent)
		onWall("FrameGilt", Vector3.new(w + 0.2, h + 0.2, 0.26), at, normal, 0.14, BRASS, Enum.Material.Metal, parent)
		local canvas =
			onWall("Canvas", Vector3.new(w, h, 0.28), at, normal, 0.15, CREAM, Enum.Material.SmoothPlastic, parent)
		paint(canvas, glyph, ink, nil, 0.72)
		return canvas
	end

	local function plant(at, parent)
		shaped(
			Enum.PartType.Cylinder,
			"Pot",
			Vector3.new(1.6, 1.7, 1.7),
			CFrame.new(at + Vector3.new(0, 0.8, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(150, 84, 58),
			Enum.Material.SmoothPlastic,
			parent
		)
		shaped(
			Enum.PartType.Cylinder,
			"PotRim",
			Vector3.new(0.3, 2, 2),
			CFrame.new(at + Vector3.new(0, 1.6, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(168, 98, 68),
			Enum.Material.SmoothPlastic,
			parent
		)
		part(
			"Stem",
			Vector3.new(0.25, 2.4, 0.25),
			at + Vector3.new(0, 2.9, 0),
			Color3.fromRGB(70, 52, 36),
			Enum.Material.Wood,
			parent
		)
		local leaf = Color3.fromRGB(52, 104, 62)
		shaped(
			Enum.PartType.Ball,
			"Leaves",
			Vector3.new(2.6, 2.6, 2.6),
			at + Vector3.new(0, 4.6, 0),
			leaf,
			Enum.Material.SmoothPlastic,
			parent
		)
		shaped(
			Enum.PartType.Ball,
			"Leaves",
			Vector3.new(1.9, 1.9, 1.9),
			at + Vector3.new(0.9, 3.7, 0.4),
			Color3.fromRGB(62, 120, 70),
			Enum.Material.SmoothPlastic,
			parent
		)
		shaped(
			Enum.PartType.Ball,
			"Leaves",
			Vector3.new(1.7, 1.7, 1.7),
			at + Vector3.new(-0.7, 3.9, -0.6),
			Color3.fromRGB(44, 92, 56),
			Enum.Material.SmoothPlastic,
			parent
		)
	end

	-- a sideboard with a lamp and a few boxed decks on it
	local function sideboard(at, normal, parent)
		local cf = CFrame.lookAt(at + normal * 1.0, at + normal * 2.0)
		local body = part(
			"Sideboard",
			Vector3.new(6.4, 3, 1.8),
			cf * CFrame.new(0, FLOOR_Y + 1.9, 0),
			WOOD,
			Enum.Material.Wood,
			parent,
			true
		)
		part(
			"SideboardTop",
			Vector3.new(6.8, 0.22, 2.1),
			cf * CFrame.new(0, FLOOR_Y + 3.5, 0),
			WOOD_DARK,
			Enum.Material.Wood,
			parent
		)
		for _, x in ipairs({ -2.6, 2.6 }) do
			part(
				"SideboardLeg",
				Vector3.new(0.35, 0.45, 0.35),
				cf * CFrame.new(x, FLOOR_Y + 0.22, -0.5),
				WOOD_DARK,
				Enum.Material.Wood,
				parent
			)
			part(
				"SideboardLeg",
				Vector3.new(0.35, 0.45, 0.35),
				cf * CFrame.new(x, FLOOR_Y + 0.22, 0.5),
				WOOD_DARK,
				Enum.Material.Wood,
				parent
			)
		end
		for _, x in ipairs({ -1.6, 1.6 }) do
			part(
				"SideboardDoor",
				Vector3.new(2.7, 2.3, 0.08),
				cf * CFrame.new(x, FLOOR_Y + 1.9, -0.92),
				WOOD_DARK,
				Enum.Material.Wood,
				parent
			)
			shaped(
				Enum.PartType.Ball,
				"Knob",
				Vector3.new(0.22, 0.22, 0.22),
				cf * CFrame.new(x - (x > 0 and 1 or -1) * 1.05, FLOOR_Y + 1.9, -1.02),
				BRASS,
				Enum.Material.Metal,
				parent
			)
		end
		-- table lamp
		local lampAt = cf * CFrame.new(-2.1, FLOOR_Y + 3.61, 0)
		shaped(
			Enum.PartType.Cylinder,
			"LampBase",
			Vector3.new(0.25, 0.9, 0.9),
			lampAt * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.pi / 2),
			BRASS,
			Enum.Material.Metal,
			parent
		)
		part(
			"LampStem",
			Vector3.new(0.16, 1.3, 0.16),
			lampAt * CFrame.new(0, 0.85, 0),
			BRASS,
			Enum.Material.Metal,
			parent
		)
		local shade = shaped(
			Enum.PartType.Cylinder,
			"LampShade",
			Vector3.new(1.1, 1.7, 1.7),
			lampAt * CFrame.new(0, 1.9, 0) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(226, 196, 150),
			Enum.Material.Neon,
			parent
		)
		shade.Transparency = 0.15
		light(shade, 0.45, 11)
		-- boxed decks
		local box = cf * CFrame.new(1.7, FLOOR_Y + 3.61, 0.1)
		part(
			"DeckBox",
			Vector3.new(0.75, 0.26, 1.05),
			box * CFrame.new(0, 0.13, 0) * CFrame.Angles(0, 0.2, 0),
			Color3.fromRGB(96, 24, 32),
			nil,
			parent
		)
		part(
			"DeckBox",
			Vector3.new(0.75, 0.26, 1.05),
			box * CFrame.new(0.05, 0.39, 0.03) * CFrame.Angles(0, -0.12, 0),
			Color3.fromRGB(34, 44, 84),
			nil,
			parent
		)
		part(
			"DeckBox",
			Vector3.new(0.75, 0.26, 1.05),
			box * CFrame.new(1.1, 0.13, -0.1) * CFrame.Angles(0, 0.6, 0),
			CREAM,
			nil,
			parent
		)
		return body
	end

	----------------------------------------------------------------------
	-- the four card rooms
	----------------------------------------------------------------------
	for index, room in ipairs(ROOMS) do
		local sx, sz = room.sx, room.sz
		local folder = Instance.new("Model")
		folder.Name = room.name .. "Room"
		folder:SetAttribute("Table", index)
		folder.Parent = lobby
		local centre = Vector3.new(sx * 27, 0, sz * 27)
		local inX, inZ = Vector3.new(-sx, 0, 0), Vector3.new(0, 0, -sz) -- from the outer walls into the room
		local wallY = HEIGHT / 2 + FLOOR_Y

		-- inner wall along x = sx*12, with the doorway (toward the hall's side passage)
		local doorFrom, doorTo, doorTop = 15.5, 24.5, 9.5
		local x = sx * INNER
		part(
			"InnerWall",
			Vector3.new(1, HEIGHT, doorFrom - INNER),
			Vector3.new(x, wallY, sz * (INNER + doorFrom) / 2),
			PLASTER,
			nil,
			folder,
			true
		)
		part(
			"InnerWall",
			Vector3.new(1, HEIGHT, HALF - doorTo),
			Vector3.new(x, wallY, sz * (doorTo + HALF) / 2),
			PLASTER,
			nil,
			folder,
			true
		)
		part(
			"InnerWall",
			Vector3.new(1, HEIGHT - doorTop, doorTo - doorFrom),
			Vector3.new(x, FLOOR_Y + (HEIGHT + doorTop) / 2, sz * (doorFrom + doorTo) / 2),
			PLASTER,
			nil,
			folder,
			true
		)
		-- door trim
		for _, z in ipairs({ doorFrom, doorTo }) do
			part(
				"DoorPost",
				Vector3.new(1.3, doorTop, 0.5),
				Vector3.new(x, FLOOR_Y + doorTop / 2, sz * z),
				WOOD,
				Enum.Material.Wood,
				folder
			)
		end
		part(
			"DoorHead",
			Vector3.new(1.3, 0.6, doorTo - doorFrom + 1),
			Vector3.new(x, FLOOR_Y + doorTop + 0.3, sz * (doorFrom + doorTo) / 2),
			WOOD,
			Enum.Material.Wood,
			folder
		)
		-- suit plaque over the door, hall side
		local plaqueAt = Vector3.new(x, FLOOR_Y + doorTop + 2.1, sz * (doorFrom + doorTo) / 2)
		local hallSide = Vector3.new(-sx, 0, 0)
		onWall("PlaqueBack", Vector3.new(3, 2.6, 0.2), plaqueAt, hallSide, 0.55, WOOD_DARK, Enum.Material.Wood, folder)
		local plaque = onWall("Plaque", Vector3.new(2.5, 2.1, 0.22), plaqueAt, hallSide, 0.58, CREAM, nil, folder)
		paint(plaque, room.suit, room.ink, nil, 0.85)

		-- inner wall along z = sz*12, with a wide opening you can see the hall through
		local winFrom, winTo, sill, head = 21, 33, 4.9, 9.6
		local z = sz * INNER
		part(
			"InnerWall",
			Vector3.new(winFrom - INNER, HEIGHT, 1),
			Vector3.new(sx * (INNER + winFrom) / 2, wallY, z),
			PLASTER,
			nil,
			folder,
			true
		)
		part(
			"InnerWall",
			Vector3.new(HALF - winTo, HEIGHT, 1),
			Vector3.new(sx * (winTo + HALF) / 2, wallY, z),
			PLASTER,
			nil,
			folder,
			true
		)
		part(
			"InnerWall",
			Vector3.new(winTo - winFrom, sill, 1),
			Vector3.new(sx * 27, FLOOR_Y + sill / 2, z),
			PLASTER,
			nil,
			folder,
			true
		)
		part(
			"InnerWall",
			Vector3.new(winTo - winFrom, HEIGHT - head, 1),
			Vector3.new(sx * 27, FLOOR_Y + (HEIGHT + head) / 2, z),
			PLASTER,
			nil,
			folder,
			true
		)
		part(
			"WindowSill",
			Vector3.new(winTo - winFrom + 0.8, 0.3, 1.6),
			Vector3.new(sx * 27, FLOOR_Y + sill + 0.15, z),
			WOOD,
			Enum.Material.Wood,
			folder
		)
		part(
			"WindowHead",
			Vector3.new(winTo - winFrom + 0.8, 0.4, 1.3),
			Vector3.new(sx * 27, FLOOR_Y + head - 0.2, z),
			WOOD,
			Enum.Material.Wood,
			folder
		)
		for _, wx in ipairs({ winFrom, winTo }) do
			part(
				"WindowPost",
				Vector3.new(0.5, head - sill, 1.3),
				Vector3.new(sx * wx, FLOOR_Y + (head + sill) / 2, z),
				WOOD,
				Enum.Material.Wood,
				folder
			)
		end

		-- panelling: room side in the room's colour, hall side in wood
		local function v(a, b)
			return Vector3.new(a, 0, b)
		end
		wainscot(v(sx * INNER, sz * HALF), v(sx * HALF, sz * HALF), inZ, room.wall, folder) -- outer z wall
		wainscot(v(sx * HALF, sz * INNER), v(sx * HALF, sz * HALF), inX, room.wall, folder) -- outer x wall
		wainscot(
			v(sx * INNER, sz * doorTo) + v(sx * 0.5, 0),
			v(sx * INNER, sz * HALF) + v(sx * 0.5, 0),
			-inX,
			room.wall,
			folder
		) -- door wall, room side
		wainscot(
			v(sx * INNER, sz * INNER) + v(sx * 0.5, 0),
			v(sx * INNER, sz * doorFrom) + v(sx * 0.5, 0),
			-inX,
			room.wall,
			folder
		)
		wainscot(
			v(sx * INNER, sz * INNER) + v(0, sz * 0.5),
			v(sx * HALF, sz * INNER) + v(0, sz * 0.5),
			-inZ,
			room.wall,
			folder
		) -- window wall, room side
		wainscot(
			v(sx * INNER, sz * doorTo) - v(sx * 0.5, 0),
			v(sx * INNER, sz * HALF) - v(sx * 0.5, 0),
			inX,
			WOOD,
			folder
		) -- hall sides
		wainscot(
			v(sx * INNER, sz * INNER) - v(sx * 0.5, 0),
			v(sx * INNER, sz * doorFrom) - v(sx * 0.5, 0),
			inX,
			WOOD,
			folder
		)
		wainscot(
			v(sx * INNER, sz * INNER) - v(0, sz * 0.5),
			v(sx * HALF, sz * INNER) - v(0, sz * 0.5),
			inZ,
			WOOD,
			folder
		)

		-- outer z wall: two pictures and two sconces
		local zWall = Vector3.new(0, 0, sz * HALF)
		picture(Vector3.new(centre.X - 5, 9, 0) + zWall, inZ, room.suit, room.ink, folder)
		picture(Vector3.new(centre.X + 5, 9, 0) + zWall, inZ, "3", Color3.fromRGB(150, 110, 48), folder)
		sconce(Vector3.new(centre.X - 11.5, 8.6, 0) + zWall, inZ, folder)
		sconce(Vector3.new(centre.X + 11.5, 8.6, 0) + zWall, inZ, folder)
		-- outer x wall: sideboard, a wide picture over it, sconces
		local xWall = Vector3.new(sx * HALF, 0, 0)
		sideboard(Vector3.new(0, 0, centre.Z) + xWall, inX, folder)
		picture(
			Vector3.new(0, 9.4, centre.Z) + xWall,
			inX,
			"♠ ♥ ♦ ♣",
			Color3.fromRGB(90, 60, 44),
			folder,
			6.2,
			2.6
		)
		sconce(Vector3.new(0, 8.6, centre.Z - 10) + xWall, inX, folder)
		sconce(Vector3.new(0, 8.6, centre.Z + 10) + xWall, inX, folder)
		plant(Vector3.new(sx * 39.2, FLOOR_Y, sz * 39.2), folder)
	end

	----------------------------------------------------------------------
	-- the hall
	----------------------------------------------------------------------
	local hall = Instance.new("Model")
	hall.Name = "Hall"
	hall.Parent = lobby
	shaped(
		Enum.PartType.Cylinder,
		"RugBorder",
		Vector3.new(0.08, 17, 17),
		CFrame.new(0, FLOOR_Y + 0.04, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(150, 118, 60),
		Enum.Material.Fabric,
		hall
	)
	shaped(
		Enum.PartType.Cylinder,
		"Rug",
		Vector3.new(0.1, 16, 16),
		CFrame.new(0, FLOOR_Y + 0.05, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(84, 22, 30),
		Enum.Material.Fabric,
		hall
	)
	-- pendant over the middle
	part(
		"PendantCord",
		Vector3.new(0.14, 2.2, 0.14),
		Vector3.new(0, HEIGHT - 1.1 + FLOOR_Y, 0),
		Color3.fromRGB(20, 20, 22),
		Enum.Material.Metal,
		hall
	)
	shaped(
		Enum.PartType.Cylinder,
		"PendantRose",
		Vector3.new(0.5, 1.4, 1.4),
		CFrame.new(0, HEIGHT - 2.3 + FLOOR_Y, 0) * CFrame.Angles(0, 0, math.pi / 2),
		BRASS,
		Enum.Material.Metal,
		hall
	)
	for i = 1, 2 do
		part(
			"PendantArm",
			Vector3.new(4.2, 0.16, 0.16),
			CFrame.new(0, HEIGHT - 2.6 + FLOOR_Y, 0) * CFrame.Angles(0, math.pi / 4 + i * math.pi / 2, 0),
			BRASS,
			Enum.Material.Metal,
			hall
		)
	end
	for i = 1, 4 do
		local a = i * math.pi / 2 + math.pi / 4
		local bulb = shaped(
			Enum.PartType.Ball,
			"PendantBulb",
			Vector3.new(0.8, 0.8, 0.8),
			Vector3.new(math.cos(a) * 2, HEIGHT - 2.75 + FLOOR_Y, math.sin(a) * 2),
			GLOW,
			Enum.Material.Neon,
			hall
		)
		if i == 1 then
			light(bulb, 0.7, 34)
		end
	end
	-- the four passage ends: panelling, a framed card back, a bench and sconces
	for _, e in ipairs({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
		local normal = Vector3.new(-e[1], 0, -e[2])
		local side = Vector3.new(e[2], 0, e[1])
		local wallPoint = Vector3.new(e[1] * HALF, 0, e[2] * HALF)
		wainscot(wallPoint - side * INNER, wallPoint + side * INNER, normal, WOOD, hall)
		local art = onWall(
			"CardBackFrame",
			Vector3.new(4.4, 5.8, 0.24),
			wallPoint + Vector3.new(0, 9, 0),
			normal,
			0.12,
			BRASS,
			Enum.Material.Metal,
			hall
		)
		local canvas = onWall(
			"CardBack",
			Vector3.new(3.8, 5.2, 0.28),
			wallPoint + Vector3.new(0, 9, 0),
			normal,
			0.14,
			Color3.fromRGB(96, 24, 32),
			nil,
			hall
		)
		paint(canvas, "3", Color3.fromRGB(214, 176, 96), nil, 0.5)
		sconce(wallPoint + Vector3.new(0, 8.6, 0) - side * 6, normal, hall)
		sconce(wallPoint + Vector3.new(0, 8.6, 0) + side * 6, normal, hall)
		local bench = CFrame.lookAt(wallPoint + normal * 1.6, wallPoint + normal * 2.6)
		part(
			"BenchSeat",
			Vector3.new(8, 0.5, 2.2),
			bench * CFrame.new(0, FLOOR_Y + 1.75, 0),
			Color3.fromRGB(84, 22, 30),
			Enum.Material.Fabric,
			hall,
			true
		)
		part(
			"BenchBase",
			Vector3.new(8.2, 1.5, 2.3),
			bench * CFrame.new(0, FLOOR_Y + 0.75, 0),
			WOOD_DARK,
			Enum.Material.Wood,
			hall,
			true
		)
	end
	-- corner posts where the passages meet, so the hall reads as built, not cut out
	for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		part(
			"CornerPost",
			Vector3.new(1.5, HEIGHT, 1.5),
			Vector3.new(c[1] * INNER, HEIGHT / 2 + FLOOR_Y, c[2] * INNER),
			WOOD,
			Enum.Material.Wood,
			hall,
			true
		)
	end

	lobby.Parent = workspace
	return count
end
