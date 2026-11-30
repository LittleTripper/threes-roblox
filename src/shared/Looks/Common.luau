--!strict
--[[
	Common — names, textures and one helper shared by the looks modules.
]]

local Common = {}

Common.AURA_NAME = "ThreesAura"
Common.HAT_NAME = "ThreesHat"

-- Roblox's own particle textures: nothing to download, nothing to moderate.
Common.SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
Common.FLAME = "rbxasset://textures/particles/fire_main.dds"
Common.SMOKE = "rbxasset://textures/particles/smoke_main.dds"

-- Drawn for this game and uploaded to Tripp's account (sources in Threes-Models/textures).
-- All four are white, so each aura tints them its own colour.
Common.MOTE = "rbxassetid://95756544931815" -- a soft round dot
Common.RING = "rbxassetid://73546614212254" -- a thin ring with a faint glow inside it
Common.CHIP = "rbxassetid://75356763209816" -- a card-room chip seen from above
Common.SUITS = "rbxassetid://135437175448173" -- spade, heart, diamond, club: a 2 x 2 sheet

-- Destroys everything called `name` inside the character.
function Common.remove(character: Model, name: string)
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant.Name == name then
			descendant:Destroy()
		end
	end
end

return Common
