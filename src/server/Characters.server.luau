--!strict
--[[
	Characters — every player walks about as their animal, never as a Roblox avatar.

	Roblox's own spawning is switched off. When a player's profile is ready this script
	builds the animal they have chosen (shared Animal.walker), wearing their hat and
	aura, and makes it their Character. It is built again when they choose a different
	animal, when it is lost, and when it falls out of the world.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Animal = require(shared.Animal)
local Catalog = require(shared.Catalog)
local Looks = require(shared.Looks)
local Types = require(shared.Types)

local PlayerData = require(script.Parent.PlayerData)

type Profile = Types.Profile

local PROFILE_WAIT = 12 -- seconds to wait for a profile before spawning the default animal
local RESPAWN_SECONDS = 1.5
local WATCH_SECONDS = 2
local LOWEST = -60 -- below this an animal has fallen out of the world
local SPAWN_RISE = 4.5 -- studs above the spawn pad an animal is set down from
local PLATE_RISE = 2.6 -- studs above the middle of the head
local PLATE_COLOR = Color3.fromRGB(246, 240, 226)
local PLATE_FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local CHARACTER_WORN = "Character" -- attribute on a walker: the item id it was built from

Players.CharacterAutoLoads = false

local waiting: { [Player]: boolean } = {} -- a new animal is owed once they stand up

local function spawnPoint(): CFrame
	local pad = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	local at = if pad then pad.CFrame else CFrame.new(0, 10, 0)
	return at + Vector3.new(0, SPAWN_RISE, 0)
end

local function namePlate(walker: Model, text: string)
	local head = walker:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local plate = Instance.new("BillboardGui")
	plate.Name = Looks.NAME_PLATE
	plate.Size = UDim2.fromScale(7, 0.9)
	plate.StudsOffsetWorldSpace = Vector3.new(0, PLATE_RISE * Animal.WALK_SCALE, 0)
	plate.MaxDistance = 70
	plate.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = PLATE_FONT
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = PLATE_COLOR
	label.TextStrokeTransparency = 0.35
	label.Parent = plate
	plate.Parent = head
end

local function wornId(player: Player): string
	local profile = PlayerData.get(player)
	return (profile and profile.wearing[Catalog.CHARACTER]) or Animal.Presets.DEFAULT
end

-- Makes the player's animal and puts them in it, at `at` or the spawn pad.
local function give(player: Player, at: CFrame?)
	if not player.Parent then
		return
	end
	local id = wornId(player)
	local walker = Animal.walker(Animal.Presets.of(id))
	walker.Name = player.Name
	walker:SetAttribute(CHARACTER_WORN, id)
	namePlate(walker, player.DisplayName)
	local profile = PlayerData.get(player)
	if profile then
		Looks.dress(walker, profile.wearing)
	end
	walker:PivotTo(at or spawnPoint())

	local old = player.Character
	player.Character = walker
	walker.Parent = workspace
	if old then
		old:Destroy()
	end
	waiting[player] = nil

	local humanoid = walker:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(function()
			task.wait(RESPAWN_SECONDS)
			if player.Character == walker then
				give(player)
			end
		end)
		humanoid.Seated:Connect(function(seated: boolean)
			if not seated and waiting[player] and player.Character == walker then
				give(player, walker:GetPivot())
			end
		end)
	end
end

-- A different animal chosen: change into it where they stand, or as soon as they get up.
PlayerData.onChanged(function(player: Player, _profile: Profile)
	local walker = player.Character
	if not walker or walker:GetAttribute(CHARACTER_WORN) == wornId(player) then
		return
	end
	local humanoid = walker:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.SeatPart then
		waiting[player] = true
	else
		give(player, walker:GetPivot())
	end
end)

local function welcome(player: Player)
	local deadline = os.clock() + PROFILE_WAIT
	while player.Parent and not PlayerData.get(player) and os.clock() < deadline do
		task.wait(0.1)
	end
	give(player)
end

Players.PlayerAdded:Connect(welcome)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(welcome, player)
end
Players.PlayerRemoving:Connect(function(player: Player)
	waiting[player] = nil
	local walker = player.Character
	if walker then
		walker:Destroy()
	end
end)

-- An animal that is gone, or has fallen out of the world, is given back at the spawn pad.
task.spawn(function()
	while true do
		task.wait(WATCH_SECONDS)
		for _, player in ipairs(Players:GetPlayers()) do
			local walker = player.Character
			if walker then
				local root = walker.PrimaryPart
				if not walker.Parent or not root then
					give(player)
				elseif root.Position.Y < LOWEST then
					root.AssemblyLinearVelocity = Vector3.zero
					walker:PivotTo(spawnPoint())
				end
			end
		end
	end
end)
