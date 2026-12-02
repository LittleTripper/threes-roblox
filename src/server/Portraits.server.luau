--!strict
--[[
	Portraits — one still copy of every character the shop sells, where clients can
	reach it, and the animals that stand in the wardrobe shop.

	The shop's cards draw a small picture of each character, so at start-up one of
	each, sitting, is put in ReplicatedStorage under Looks.PORTRAITS, named by item id.
	Those are never shown in the world.

	The wardrobe's show stands were built (by the lobby builder) holding the old toy
	animals, each a model called Character_<item id>. Each is swapped here for the same
	character built from the character kit, on the same spot.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Animal = require(shared:WaitForChild("Animal"))
local Catalog = require(shared:WaitForChild("Catalog"))
local Looks = require(shared:WaitForChild("Looks"))

local STAND_PREFIX = "Character_"

local folder = Instance.new("Folder")
folder.Name = Looks.PORTRAITS
for _, item in ipairs(Catalog.ofKind(Catalog.CHARACTER)) do
	local copy = Animal.seat(Animal.Presets.of(item.id))
	copy.Name = item.id
	-- at the middle of nowhere, so a picture's camera knows where to look
	copy:PivotTo(CFrame.new())
	copy.Parent = folder
end
folder.Parent = ReplicatedStorage

local lobby = workspace:WaitForChild("ThreesLobby")
for _, old in ipairs(lobby:GetDescendants()) do
	if old:IsA("Model") and string.sub(old.Name, 1, #STAND_PREFIX) == STAND_PREFIX then
		local animal = Animal.seat(Animal.Presets.of(string.sub(old.Name, #STAND_PREFIX + 1)))
		animal.Name = old.Name
		animal:PivotTo(old:GetPivot())
		animal.Parent = old.Parent
		old:Destroy()
	end
end
