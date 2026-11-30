--!strict
--[[
	Auras — wraps a character in drifting particles and a soft light.
]]

local Common = require(script.Parent.Common)

local Auras = {}

local AURA_NAME = Common.AURA_NAME
local SPARKLE = Common.SPARKLE
local FLAME = Common.FLAME
local SMOKE = Common.SMOKE

type Aura = {
	texture: string,
	from: Color3,
	to: Color3,
	size: number,
	rate: number,
	life: number,
	rise: number, -- studs per second upward (negative falls)
	drift: number, -- sideways speed
	glow: number, -- 0 dull .. 1 burns bright
	light: number, -- brightness of the light it casts on you
}

local AURAS: { [string]: Aura } = {
	ember = {
		texture = FLAME,
		from = Color3.fromRGB(255, 196, 110),
		to = Color3.fromRGB(214, 70, 30),
		size = 1.62,
		rate = 35,
		life = 1.1,
		rise = 2.6,
		drift = 0.5,
		glow = 0.9,
		light = 0.9,
	},
	frost = {
		texture = SPARKLE,
		from = Color3.fromRGB(226, 244, 255),
		to = Color3.fromRGB(120, 180, 240),
		size = 0.81,
		rate = 40,
		life = 2.2,
		rise = -0.9,
		drift = 0.5,
		glow = 0.7,
		light = 0.6,
	},
	lucky = {
		texture = SPARKLE,
		from = Color3.fromRGB(180, 255, 170),
		to = Color3.fromRGB(40, 170, 80),
		size = 0.9,
		rate = 30,
		life = 1.8,
		rise = 1.2,
		drift = 1.4,
		glow = 0.8,
		light = 0.6,
	},
	midnight = {
		texture = SMOKE,
		from = Color3.fromRGB(120, 80, 200),
		to = Color3.fromRGB(30, 20, 60),
		size = 2.88,
		rate = 22,
		life = 1.8,
		rise = 0.9,
		drift = 0.4,
		glow = 0.15,
		light = 0.5,
	},
	royal = {
		texture = SPARKLE,
		from = Color3.fromRGB(255, 240, 180),
		to = Color3.fromRGB(214, 172, 84),
		size = 1.08,
		rate = 55,
		life = 1.6,
		rise = 1.6,
		drift = 0.9,
		glow = 1,
		light = 1.1,
	},
}

local function root(character: Model): BasePart?
	local part = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
	return if part and part:IsA("BasePart") then part else nil
end

-- Wraps the character in the named aura; nil (or an unknown name) takes it off.
function Auras.set(character: Model, id: string?)
	Common.remove(character, AURA_NAME)
	local aura = id and AURAS[id]
	local anchor = root(character)
	if not aura or not anchor then
		return
	end
	-- an unseen box round the body: the particles are born anywhere inside it
	local holder = Instance.new("Part")
	holder.Name = AURA_NAME
	holder.Size = Vector3.new(4, 5.6, 4)
	holder.CFrame = anchor.CFrame
	holder.Transparency = 1
	holder.CanCollide = false
	holder.CanTouch = false
	holder.CanQuery = false
	holder.Massless = true
	holder.Anchored = anchor.Anchored
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = holder
	weld.Parent = holder
	holder.Parent = character

	local particles = Instance.new("ParticleEmitter")
	particles.Texture = aura.texture
	particles.Color = ColorSequence.new(aura.from, aura.to)
	particles.LightEmission = aura.glow
	particles.LightInfluence = 0
	particles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, aura.size * 0.4),
		NumberSequenceKeypoint.new(0.3, aura.size),
		NumberSequenceKeypoint.new(1, 0),
	})
	particles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	particles.Lifetime = NumberRange.new(aura.life * 0.7, aura.life)
	particles.Rate = aura.rate
	particles.Speed = NumberRange.new(aura.drift * 0.5, aura.drift)
	particles.SpreadAngle = Vector2.new(180, 180)
	particles.Acceleration = Vector3.new(0, aura.rise, 0)
	particles.Rotation = NumberRange.new(0, 360)
	particles.RotSpeed = NumberRange.new(-40, 40)
	particles.Shape = Enum.ParticleEmitterShape.Box
	particles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	particles.LockedToPart = false
	particles.Parent = holder

	local light = Instance.new("PointLight")
	light.Color = aura.from
	light.Brightness = aura.light
	light.Range = 9
	light.Shadows = false
	light.Parent = holder
end

return Auras
