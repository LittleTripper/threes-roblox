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

local PLATE_OVER_EARS = 2.1 -- studs from the top of the head to a name plate's middle: clear of tall ears
local PLATE_OVER_HAT = 0.7 -- studs from the top of a hat to a name plate's middle
local PLATE_COLOR = Color3.fromRGB(246, 240, 226)
local PLATE_FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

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

local function headOf(animal: Model): BasePart?
	local head = animal:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then head else nil
end

-- Sets an animal's name plate (if it has one) over its head and clear of the hat it wears.
local function liftPlate(animal: Model, hat: string?)
	local head = headOf(animal)
	local plate = head and head:FindFirstChild(Looks.NAME_PLATE)
	if not (head and plate and plate:IsA("BillboardGui")) then
		return
	end
	local scale = animal:GetAttribute("HatScale")
	local hatTop = Hats.height(hat) * (if typeof(scale) == "number" then scale else 1)
	local rise = math.max(PLATE_OVER_EARS, if hatTop > 0 then hatTop + PLATE_OVER_HAT else 0)
	plate.StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y / 2 + rise, 0)
end

-- Puts a name over a walking animal's head (for a player, the body their character carries).
function Looks.namePlate(animal: Model, text: string)
	local head = headOf(animal)
	if not head then
		return
	end
	local plate = Instance.new("BillboardGui")
	plate.Name = Looks.NAME_PLATE
	plate.Size = UDim2.fromScale(7, 0.9)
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
	liftPlate(animal, nil)
end

-- Wears what a profile's `wearing` says on an animal that walks (for a player, the body
-- their character carries). Characters themselves are handled at the table, not here.
function Looks.dress(animal: Model, wearing: { [string]: string })
	Looks.setAura(animal, wearing.aura)
	Looks.setHat(animal, wearing.hat)
	liftPlate(animal, wearing.hat)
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

-- Hides a whole animal (a toy animal is sitting in for it), or shows it again. For a
-- player, pass the body their character carries (Animal.bodyOf).
function Looks.setHidden(animal: Model, hidden: boolean)
	for _, descendant in ipairs(animal:GetDescendants()) do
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
	local plate = animal:FindFirstChild(Looks.NAME_PLATE, true)
	if plate and plate:IsA("BillboardGui") then
		plate.Enabled = not hidden
	end
end

return Looks
