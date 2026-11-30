--!strict
--[[
	ThreesLobbyBuilder — builds the card club: a lounge with four private card
	rooms, one per table.

	Run it from Studio in edit mode:
		require(game.ServerStorage.ThreesLobbyBuilder)()
	Nothing runs it in a live game; the model it leaves in Workspace is what ships.

	Style (see the project's style reference): real-room proportions, a low
	ceiling, papered walls over wood panelling, warm light that comes from lamps
	you can see, and a few props made with care.

		Kit       measurements, colours, basic pieces
		Fittings  panelling, lamps, pictures, furniture
		Rooms     the four card rooms
		Hall      the lounge between them
]]

local Hall = require(script.Hall)
local Kit = require(script.Kit)
local Rooms = require(script.Rooms)

local MODEL_NAME = "ThreesLobby"

local function shell(lobby: Instance)
	local span = Kit.HALF * 2
	local floor = Kit.block(
		lobby,
		"Floor",
		Vector3.new(span, 0.3, span),
		Vector3.new(0, 0.15, 0),
		Color3.fromRGB(120, 86, 60),
		nil,
		true
	)
	Kit.texture(floor, Enum.Material.WoodPlanks, Kit.PARQUET)
	local ceilingAt = Vector3.new(0, Kit.FLOOR_Y + Kit.HEIGHT + 0.25, 0)
	Kit.block(lobby, "Ceiling", Vector3.new(span, 0.5, span), ceilingAt, Kit.PLASTER, Enum.Material.Plaster, true)

	local wallY = Kit.FLOOR_Y + Kit.HEIGHT / 2
	local edge = Kit.HALF + 0.5
	for _, side in { -1, 1 } do
		local alongX = Kit.block(
			lobby,
			"OuterWall",
			Vector3.new(span + 2, Kit.HEIGHT, 1),
			Vector3.new(0, wallY, side * edge),
			Kit.PAPER,
			nil,
			true
		)
		local alongZ = Kit.block(
			lobby,
			"OuterWall",
			Vector3.new(1, Kit.HEIGHT, span + 2),
			Vector3.new(side * edge, wallY, 0),
			Kit.PAPER,
			nil,
			true
		)
		Kit.texture(alongX, Enum.Material.Plaster, Kit.WALLPAPER)
		Kit.texture(alongZ, Enum.Material.Plaster, Kit.WALLPAPER)
		-- beams give the low ceiling some shape
		local beamY = Kit.FLOOR_Y + Kit.HEIGHT - 0.4
		Kit.block(
			lobby,
			"Beam",
			Vector3.new(1.2, 0.8, span),
			Vector3.new(side * 27, beamY, 0),
			Kit.WOOD_DARK,
			Enum.Material.Wood
		)
		Kit.block(
			lobby,
			"Beam",
			Vector3.new(span, 0.8, 1.2),
			Vector3.new(0, beamY, side * 27),
			Kit.WOOD_DARK,
			Enum.Material.Wood
		)
		Kit.block(
			lobby,
			"Beam",
			Vector3.new(1.2, 0.8, span),
			Vector3.new(side * Kit.INNER, beamY, 0),
			Kit.WOOD_DARK,
			Enum.Material.Wood
		)
		Kit.block(
			lobby,
			"Beam",
			Vector3.new(span, 0.8, 1.2),
			Vector3.new(0, beamY, side * Kit.INNER),
			Kit.WOOD_DARK,
			Enum.Material.Wood
		)
	end
end

-- Rebuilds the club in Workspace and returns how many parts it is made of.
return function(): number
	local old = workspace:FindFirstChild(MODEL_NAME)
	if old then
		old:Destroy()
	end
	Kit.count = 0
	local lobby = Instance.new("Model")
	lobby.Name = MODEL_NAME
	shell(lobby)
	for index, room in ipairs(Rooms.LIST) do
		Rooms.build(lobby, index, room)
	end
	Hall.build(lobby)
	lobby.Parent = workspace
	return Kit.count
end
