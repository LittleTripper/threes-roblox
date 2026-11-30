--!strict
--[[
	Portraits — one still copy of every character the shop sells, where clients can
	reach it.

	The animals live in ServerStorage, which clients cannot see. The shop's cards
	draw a small picture of each character, so at start-up a copy of each, in its own
	colours, is put in ReplicatedStorage under Looks.PORTRAITS, named by item id.
	They are never shown in the world.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared:WaitForChild("Catalog"))
local Looks = require(shared:WaitForChild("Looks"))

local template = ServerStorage:WaitForChild("ThreesTableTemplate")

local folder = Instance.new("Folder")
folder.Name = Looks.PORTRAITS
for _, item in ipairs(Catalog.ofKind(Catalog.CHARACTER)) do
	local animal = item.bot and template:FindFirstChild("Bot" .. item.bot)
	if animal and animal:IsA("Model") then
		local copy = animal:Clone()
		copy.Name = item.id
		Looks.tint(copy, item.tint)
		-- stood at the middle of nowhere, so a picture's camera knows where to look
		copy:PivotTo(CFrame.new())
		copy.Parent = folder
	end
end
folder.Parent = ReplicatedStorage
