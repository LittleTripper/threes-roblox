--!strict
--[[
	ThreesLobbyBuilder — builds the whole place you walk around in: a town
	square at night with a fountain, the card club and the wardrobe shop.

	Run it from Studio in edit mode:
		require(game.ServerStorage.ThreesLobbyBuilder)()
	Nothing runs it in a live game; the model it leaves in Workspace is what ships.

	Style (see the project's style reference): a warm, lamp-lit night. Light
	comes from things you can see: windows, street lamps, signs, the fire.
	Indoors, papered walls over wood panelling.

		Kit       measurements, colours, basic pieces
		Fittings  indoor panelling, lamps, pictures, furniture
		Features  fireplace, animals on show, hanging lamp
		Street    house fronts, street lamps, trees, fountain, gate
		Square    the square itself
		Club      the card club (four tables)
		Shop      the wardrobe
]]

local Lighting = game:GetService("Lighting")

local Club = require(script.Club)
local Kit = require(script.Kit)
local Shop = require(script.Shop)
local Square = require(script.Square)

local MODEL_NAME = "ThreesLobby"
local ARRIVE_AT = Vector3.new(0, 0.9, 46) -- just inside the gate

-- A moonless-looking night that still lets you read a wall across the square.
local function night()
	Lighting.ClockTime = 0
	Lighting.Brightness = 0.5
	Lighting.Ambient = Color3.fromRGB(58, 54, 66)
	Lighting.OutdoorAmbient = Color3.fromRGB(46, 52, 78)
	Lighting.ColorShift_Top = Color3.fromRGB(120, 140, 200)
	Lighting.EnvironmentDiffuseScale = 0.3
	Lighting.EnvironmentSpecularScale = 0.3
	Lighting.ExposureCompensation = 0
	Lighting.GlobalShadows = true
end

local function arrival()
	local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
	if spawn then
		spawn.CFrame = CFrame.lookAt(ARRIVE_AT, Vector3.new(0, ARRIVE_AT.Y, 0))
	end
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate.Transparency = 1 -- the square has its own ground
		baseplate.CastShadow = false
	end
end

-- Rebuilds the place in Workspace and returns how many parts it is made of.
return function(): number
	local old = workspace:FindFirstChild(MODEL_NAME)
	if old then
		old:Destroy()
	end
	Kit.count = 0
	local lobby = Instance.new("Model")
	lobby.Name = MODEL_NAME
	Square.build(lobby)
	task.wait()
	Club.build(lobby)
	task.wait()
	Shop.build(lobby)
	lobby.Parent = workspace
	night()
	arrival()
	return Kit.count
end
