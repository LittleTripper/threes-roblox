--!strict
--[[
	Characters — every player walks about as their animal, never as a Roblox avatar.

	Roblox's own spawning is switched off. When a player's profile is ready this script
	builds the animal they have chosen (shared Animal.walker), wearing their hat and
	aura, and makes it their Character. It is built again when they choose a different
	animal, when it is lost, and when it falls out of the world.

	The animal you see is the character's Body, kept in Workspace.ThreesAnimals beside
	it (see Animal for why); it goes when its character goes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Animal = require(shared.Animal)
local Looks = require(shared.Looks)
local Types = require(shared.Types)

local PlayerData = require(script.Parent.PlayerData)

type Profile = Types.Profile

local PROFILE_WAIT = 12 -- seconds to wait for a profile before spawning the default animal
local RESPAWN_SECONDS = 1.5
local WATCH_SECONDS = 2
local LOWEST = -60 -- below this an animal has fallen out of the world
local SPAWN_RISE = 4.5 -- studs above the spawn pad an animal is set down from
local BUBBLE_RISE = 5.8 -- studs a chat bubble is lifted, from the top of the root to over the name (and a hat)
local LOOK_WORN = "Look" -- attribute on a walker: the signature of the look it was built from
local BODIES = "ThreesAnimals" -- folder in Workspace for the animals the characters carry

Players.CharacterAutoLoads = false

local bodies = workspace:FindFirstChild(BODIES)
if not bodies then
	bodies = Instance.new("Folder")
	bodies.Name = BODIES
	bodies.Parent = workspace
end

-- Roblox hangs a chat bubble on a character's HumanoidRootPart, which is all a character
-- is here: lift it over the animal's head and name.
local bubbles = TextChatService:FindFirstChildOfClass("BubbleChatConfiguration")
if bubbles then
	bubbles.VerticalStudsOffset = BUBBLE_RISE
end

local waiting: { [Player]: boolean } = {} -- a new animal is owed once they stand up

local function spawnPoint(): CFrame
	local pad = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	local at = if pad then pad.CFrame else CFrame.new(0, 10, 0)
	return at + Vector3.new(0, SPAWN_RISE, 0)
end

local function wearing(player: Player): { [string]: string }
	local profile = PlayerData.get(player)
	return if profile then profile.wearing else {}
end

-- Makes the player's animal and puts them in it, at `at` or the spawn pad.
local function give(player: Player, at: CFrame?)
	if not player.Parent then
		return
	end
	local worn = wearing(player)
	local walker, body = Animal.walker(Animal.lookFor(worn))
	walker.Name = player.Name
	walker:SetAttribute(LOOK_WORN, Animal.signature(worn))
	body.Name = player.Name
	-- always there for its owner, whose camera follows it; for everybody else it streams
	-- in and out whole
	body.ModelStreamingMode = Enum.ModelStreamingMode.PersistentPerPlayer
	body:AddPersistentPlayer(player)
	Looks.namePlate(body, player.DisplayName)
	local profile = PlayerData.get(player)
	if profile then
		Looks.dress(body, profile.wearing)
	end
	Animal.pivotWalker(walker, at or spawnPoint())
	walker.Destroying:Once(function()
		body:Destroy()
	end)

	local old = player.Character
	body.Parent = bodies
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

-- A different animal or layer chosen: change into it where they stand, or as soon as they get up.
PlayerData.onChanged(function(player: Player, _profile: Profile)
	local walker = player.Character
	if not walker or walker:GetAttribute(LOOK_WORN) == Animal.signature(wearing(player)) then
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
					Animal.pivotWalker(walker, spawnPoint())
				end
			end
		end
	end
end)
