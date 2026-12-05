--!strict
--[[
	Townsfolk — stands the square's animals where shared Townsfolk says, each with a
	Talk prompt. The client's Townsfolk script brings them to life and does the talking.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Animal = require(shared.Animal)
local Townsfolk = require(shared.Townsfolk)

local REACH = 11 -- studs from which you can talk
local SEARCH_FROM = 40 -- studs up, to look down from for the ground

local lobby = workspace:WaitForChild("ThreesLobby")

local function groundAt(at: Vector3): Vector3
	local only = RaycastParams.new()
	only.FilterType = Enum.RaycastFilterType.Include
	only.FilterDescendantsInstances = { lobby }
	local hit = workspace:Raycast(Vector3.new(at.X, SEARCH_FROM, at.Z), Vector3.new(0, -SEARCH_FROM * 2, 0), only)
	return if hit then hit.Position else Vector3.new(at.X, 0, at.Z)
end

local folder = Instance.new("Folder")
folder.Name = Townsfolk.FOLDER
for _, one in ipairs(Townsfolk.LOCALS) do
	local model = Animal.stand(Animal.Presets.of(one.id))
	model.Name = one.name
	model:SetAttribute(Townsfolk.ID, one.id)
	local feet = groundAt(one.at)
	model:PivotTo(CFrame.lookAt(feet, Vector3.new(one.toward.X, feet.Y, one.toward.Z)))

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Talk"
	prompt.ObjectText = one.name
	prompt.MaxActivationDistance = REACH
	prompt.RequiresLineOfSight = false
	prompt.Parent = model:FindFirstChild("Head")
	model.Parent = folder
end
folder.Parent = workspace
