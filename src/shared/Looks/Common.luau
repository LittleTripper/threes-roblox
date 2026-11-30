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

-- Destroys everything called `name` inside the character.
function Common.remove(character: Model, name: string)
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant.Name == name then
			descendant:Destroy()
		end
	end
end

return Common
