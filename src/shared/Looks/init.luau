--!strict
--[[
	Looks — everything a player can wear or show off: auras, hats, character colours
	and win moments.

	Shared so the server can dress the animal you walk about as and the shop can dress
	its mannequin with exactly the same thing. Everything is built from parts and
	Roblox's own particle textures: nothing to download, nothing to moderate.
]]

local Types = require(script.Parent.Types)
local Auras = require(script.Auras)
local Common = require(script.Common)
local Hats = require(script.Hats)
local WinMoments = require(script.WinMoments)

local Looks = {}

local AURA_NAME = Common.AURA_NAME
local HIDDEN = "ThreesShown" -- attribute holding a part's own transparency while it is hidden

-- Wraps the character in the named aura; nil (or an unknown name) takes it off.
Looks.setAura = Auras.set
Looks.buildHat = Hats.build

-- The game's own particle pictures, for screens that want to draw with them too.
Looks.MOTE, Looks.RING, Looks.CHIP, Looks.SUITS = Common.MOTE, Common.RING, Common.CHIP, Common.SUITS
-- The folder in ReplicatedStorage where the server keeps one still copy of every character,
-- for the shop to draw its pictures from (see the server's Portraits script).
Looks.PORTRAITS = "ThreesPortraits"
Looks.NAME_PLATE = "ThreesName" -- the BillboardGui over a walking animal's head

-- Puts the named hat on the character's head; nil (or an unknown name) takes it off.
Looks.setHat = Hats.set

-- Plays the named win moment over a spot, inside `parent`. Unknown names do nothing.
Looks.celebrate = WinMoments.play

----------------------------------------------------------------------
-- characters
----------------------------------------------------------------------

-- Which of an animal's parts take which of a tint's colours.
local TINTED: { [string]: string } = {
	Head = "fur",
	Lower = "fur",
	ArmRPaw = "fur",
	ArmLPaw = "fur",
	Body = "clothes",
	ArmR = "clothes",
	ArmL = "clothes",
	Bow = "bow",
	Accent = "accent",
	EarIn = "ears",
}

-- Recolours a toy animal into one of the characters built from it.
function Looks.tint(animal: Model, tint: Types.Tint?)
	if not tint then
		return
	end
	local colors = tint :: { [string]: Color3 }
	for _, part in ipairs(animal:GetChildren()) do
		local role = TINTED[part.Name]
		local color = role and colors[role]
		if color and part:IsA("BasePart") then
			part.Color = color
		end
	end
end

-- Wears what a profile's `wearing` says (characters are handled at the table, not here).
function Looks.dress(character: Model, wearing: { [string]: string })
	Looks.setAura(character, wearing.aura)
	Looks.setHat(character, wearing.hat)
end

local ANIMAL_MIDDLE = 2.8 -- studs above a toy animal's pivot: the middle of its body

-- The same for the toy animal a player sits as at a table.
function Looks.dressAnimal(animal: Model, wearing: { [string]: string })
	Looks.setAura(animal, wearing.aura, animal:GetPivot().Position + Vector3.new(0, ANIMAL_MIDDLE, 0))
	Hats.setOnAnimal(animal, wearing.hat)
end

local function setTransparency(instance: Instance, hidden: boolean, own: number)
	local shown = instance:GetAttribute(HIDDEN)
	local target = instance :: any
	if hidden and shown == nil then
		instance:SetAttribute(HIDDEN, own)
		target.Transparency = 1
	elseif not hidden and typeof(shown) == "number" then
		target.Transparency = shown
		instance:SetAttribute(HIDDEN, nil)
	end
end

-- Hides a whole character (a toy animal is sitting in for it), or shows it again.
function Looks.setHidden(character: Model, hidden: boolean)
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant.Name ~= AURA_NAME then
			setTransparency(descendant, hidden, descendant.Transparency)
		elseif descendant:IsA("Decal") then
			setTransparency(descendant, hidden, descendant.Transparency)
		elseif descendant:IsA("ParticleEmitter") then
			descendant.Enabled = not hidden
		elseif descendant:IsA("Light") then
			descendant.Enabled = not hidden
		end
	end
	local plate = character:FindFirstChild(Looks.NAME_PLATE, true)
	if plate and plate:IsA("BillboardGui") then
		plate.Enabled = not hidden
	end
end

return Looks
