--!strict
--[[
	Auras — the glow a player wears.

	An aura is a few quiet layers, not one loud one: dust that drifts up round the
	body, something low about the feet, a ring of light on the floor, sometimes a
	halo. AuraList says what each aura is made of; this builds it on a character.
]]

local AuraList = require(script.Parent.AuraList)
local Common = require(script.Parent.Common)

local Auras = {}

local AURA_NAME = Common.AURA_NAME

type Place = AuraList.Place
type Layer = AuraList.Layer

-- Where each kind of layer is born, as a box set against the middle of the body.
local HOLDERS: { [Place]: { size: Vector3, offset: Vector3 } } = {
	body = { size = Vector3.new(4, 5.2, 4), offset = Vector3.new(0, 0, 0) },
	feet = { size = Vector3.new(3.4, 0.2, 3.4), offset = Vector3.new(0, -2.8, 0) },
	floor = { size = Vector3.new(0.2, 0.2, 0.2), offset = Vector3.new(0, -2.85, 0) },
	crown = { size = Vector3.new(0.2, 0.2, 0.2), offset = Vector3.new(0, 3.1, 0) },
}

local function root(character: Model): BasePart?
	local part = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
	return if part and part:IsA("BasePart") then part else nil
end

-- An unseen part fixed to the body, for one kind of layer to be born in.
local function holder(character: Model, anchor: BasePart, middle: Vector3, place: Place): Part
	local spec = HOLDERS[place]
	local part = Instance.new("Part")
	part.Name = AURA_NAME
	part.Size = spec.size
	part.CFrame = CFrame.new(middle + spec.offset)
	part.Transparency = 1
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.Anchored = anchor.Anchored
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
	part.Parent = character
	return part
end

local function emitter(layer: Layer, parent: Part)
	local flat = layer.place == "floor" or layer.place == "crown"
	local clearest = layer.faint or 0.1
	local particles = Instance.new("ParticleEmitter")
	particles.Texture = layer.texture
	particles.Color = ColorSequence.new(layer.from, layer.to or layer.from)
	particles.LightEmission = layer.glow or 0.5
	particles.LightInfluence = 0
	particles.Lifetime = NumberRange.new(layer.life * 0.75, layer.life)
	particles.Rate = layer.rate
	particles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, clearest),
		NumberSequenceKeypoint.new(0.7, clearest + (1 - clearest) * 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	if flat then
		-- lies level and widens as it fades: light spreading, not a thing flying
		particles.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		particles.EmissionDirection = Enum.NormalId.Top
		particles.Speed = NumberRange.new(0.01)
		particles.SpreadAngle = Vector2.zero
		particles.LockedToPart = true
		particles.Size = NumberSequence.new(layer.size * 0.55, layer.size)
	else
		local drift = layer.drift or 0
		particles.Speed = NumberRange.new(drift * 0.5, drift)
		particles.SpreadAngle = Vector2.new(180, 180)
		particles.Acceleration = Vector3.new(0, layer.rise or 0, 0)
		particles.Shape = Enum.ParticleEmitterShape.Box
		particles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		particles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, layer.size * 0.5),
			NumberSequenceKeypoint.new(0.3, layer.size),
			NumberSequenceKeypoint.new(1, layer.size * 0.6),
		})
		particles.Rotation = NumberRange.new(0, 360)
	end
	local spin = layer.spin or 0
	particles.RotSpeed = NumberRange.new(-spin, spin)
	if layer.sheet then
		-- each particle keeps the one picture it was born with
		particles.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
		particles.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		particles.FlipbookFramerate = NumberRange.new(0)
		particles.FlipbookStartRandom = true
		particles.Rotation = NumberRange.new(-12, 12)
	end
	particles.Parent = parent
end

-- Wraps the character in the named aura; nil (or an unknown name) takes it off. `middle`
-- is the middle of the body when that is not where the root part is (a toy animal).
function Auras.set(character: Model, id: string?, middle: Vector3?)
	Common.remove(character, AURA_NAME)
	local aura = id and AuraList[id]
	local anchor = root(character)
	if not aura or not anchor then
		return
	end
	local centre = middle or anchor.Position
	local holders: { [Place]: Part } = {}
	for _, layer in aura.layers do
		local part = holders[layer.place]
		if not part then
			part = holder(character, anchor, centre, layer.place)
			holders[layer.place] = part
		end
		emitter(layer, part)
	end
	local light = Instance.new("PointLight")
	light.Color = aura.light
	light.Brightness = aura.brightness
	light.Range = 9
	light.Shadows = false
	local body: Place = "body"
	light.Parent = holders[body] or holder(character, anchor, centre, body)
end

return Auras
