--!strict
--[[
	Looks — puts an aura or a hat on a character, and takes it off again.

	Shared so the server can dress the real avatar and the shop can dress the
	mannequin with exactly the same thing. Everything is built from parts and
	Roblox's own particle textures: nothing to download, nothing to moderate.
]]

local Types = require(script.Parent.Types)

local Looks = {}

local AURA_NAME = "ThreesAura"
local HAT_NAME = "ThreesHat"
local HIDDEN = "ThreesShown" -- attribute holding a part's own transparency while it is hidden

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FLAME = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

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

local function remove(character: Model, name: string)
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant.Name == name then
			descendant:Destroy()
		end
	end
end

-- Wraps the character in the named aura; nil (or an unknown name) takes it off.
function Looks.setAura(character: Model, id: string?)
	remove(character, AURA_NAME)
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

----------------------------------------------------------------------
-- hats
----------------------------------------------------------------------

type Piece = {
	shape: Enum.PartType,
	size: Vector3,
	at: CFrame, -- from the top of the head
	color: Color3,
	material: Enum.Material?,
}

local GOLD = Color3.fromRGB(226, 184, 84)
local INK = Color3.fromRGB(24, 22, 26)
local UP = CFrame.Angles(0, 0, math.pi / 2) -- stands a cylinder on its end

local function disc(diameter: number, height: number, y: number, color: Color3, material: Enum.Material?): Piece
	return {
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(height, diameter, diameter),
		at = CFrame.new(0, y, 0) * UP,
		color = color,
		material = material,
	}
end

local function crownPoints(): { Piece }
	local pieces: { Piece } = { disc(1.3, 0.35, 0.12, GOLD, Enum.Material.Metal) }
	for i = 1, 6 do
		local turn = CFrame.Angles(0, i * math.pi / 3, 0)
		table.insert(pieces, {
			shape = Enum.PartType.Block,
			size = Vector3.new(0.26, 0.5, 0.12),
			at = turn * CFrame.new(0, 0.5, 0.58),
			color = GOLD,
			material = Enum.Material.Metal,
		})
		table.insert(pieces, {
			shape = Enum.PartType.Ball,
			size = Vector3.one * 0.2,
			at = turn * CFrame.new(0, 0.82, 0.58),
			color = if i % 2 == 0 then Color3.fromRGB(190, 40, 60) else Color3.fromRGB(60, 150, 190),
			material = Enum.Material.Neon,
		})
	end
	return pieces
end

local HATS: { [string]: { Piece } } = {
	party = {
		disc(1.0, 0.3, 0.1, Color3.fromRGB(58, 150, 150)),
		disc(0.76, 0.3, 0.4, Color3.fromRGB(236, 226, 204)),
		disc(0.52, 0.3, 0.7, Color3.fromRGB(214, 110, 44)),
		disc(0.28, 0.3, 1.0, Color3.fromRGB(58, 150, 150)),
		{ shape = Enum.PartType.Ball, size = Vector3.one * 0.3, at = CFrame.new(0, 1.25, 0), color = GOLD },
	},
	tophat = {
		disc(1.9, 0.1, 0.02, INK),
		disc(1.2, 1.2, 0.65, INK),
		disc(1.24, 0.22, 0.2, Color3.fromRGB(132, 30, 42)),
	},
	dealer = {
		disc(1.34, 0.26, 0.0, Color3.fromRGB(30, 62, 62)),
		{
			shape = Enum.PartType.Block,
			size = Vector3.new(1.3, 0.06, 0.8),
			at = CFrame.new(0, -0.1, -0.85) * CFrame.Angles(math.rad(-12), 0, 0),
			color = Color3.fromRGB(46, 140, 110),
			material = Enum.Material.Glass,
		},
	},
	crown = crownPoints(),
}

-- Puts the named hat on the character's head; nil (or an unknown name) takes it off.
function Looks.setHat(character: Model, id: string?)
	remove(character, HAT_NAME)
	local pieces = id and HATS[id]
	local head = character:FindFirstChild("Head")
	if not pieces or not head or not head:IsA("BasePart") then
		return
	end
	local hat = Instance.new("Model")
	hat.Name = HAT_NAME
	local crownOfHead = head.CFrame * CFrame.new(0, head.Size.Y / 2, 0)
	for _, piece in ipairs(pieces) do
		local part = Instance.new("Part")
		part.Name = "HatPiece"
		part.Shape = piece.shape
		part.Size = piece.size
		part.CFrame = crownOfHead * piece.at
		part.Color = piece.color
		part.Material = piece.material or Enum.Material.SmoothPlastic
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part.Anchored = head.Anchored
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = hat
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = part
		weld.Parent = part
	end
	hat.Parent = character
end

----------------------------------------------------------------------
-- win moments
----------------------------------------------------------------------

type Burst = {
	texture: string,
	colors: { Color3 },
	count: number, -- particles per colour
	speed: number,
	life: number,
	size: number,
	fall: number, -- downward pull
	lift: number, -- how far above the spot it starts
	repeats: number, -- bursts, half a second apart
	wide: boolean, -- rains from a wide patch (otherwise bursts from a point)
}

local BURSTS: { [string]: Burst } = {
	confetti = {
		texture = SPARKLE,
		colors = {
			Color3.fromRGB(214, 70, 80),
			Color3.fromRGB(58, 150, 150),
			Color3.fromRGB(226, 184, 84),
			Color3.fromRGB(110, 200, 120),
		},
		count = 28,
		speed = 16,
		life = 2.4,
		size = 0.5,
		fall = 14,
		lift = 1,
		repeats = 1,
		wide = false,
	},
	fireworks = {
		texture = SPARKLE,
		colors = { Color3.fromRGB(255, 120, 90), Color3.fromRGB(120, 190, 255), Color3.fromRGB(255, 230, 140) },
		count = 36,
		speed = 13,
		life = 1.3,
		size = 0.7,
		fall = 5,
		lift = 6,
		repeats = 3,
		wide = false,
	},
	goldrain = {
		texture = SPARKLE,
		colors = { Color3.fromRGB(255, 226, 140), Color3.fromRGB(226, 184, 84) },
		count = 70,
		speed = 2,
		life = 2.6,
		size = 0.55,
		fall = 9,
		lift = 9,
		repeats = 2,
		wide = true,
	},
}

-- Plays the named win moment over a spot, inside `parent`. Unknown names do nothing.
function Looks.celebrate(parent: Instance, at: Vector3, id: string?)
	local burst = id and BURSTS[id]
	if not burst then
		return
	end
	local source = Instance.new("Part")
	source.Name = "ThreesWinMoment"
	source.Anchored = true
	source.CanCollide = false
	source.CanTouch = false
	source.CanQuery = false
	source.Transparency = 1
	source.Size = if burst.wide then Vector3.new(9, 0.2, 9) else Vector3.new(0.4, 0.4, 0.4)
	source.Position = at + Vector3.new(0, burst.lift, 0)
	source.Parent = parent
	local emitters: { ParticleEmitter } = {}
	for _, color in ipairs(burst.colors) do
		local particles = Instance.new("ParticleEmitter")
		particles.Texture = burst.texture
		particles.Color = ColorSequence.new(color)
		particles.LightEmission = 0.7
		particles.LightInfluence = 0
		particles.Size = NumberSequence.new(burst.size, burst.size * 0.4)
		particles.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.7, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		particles.Lifetime = NumberRange.new(burst.life * 0.6, burst.life)
		particles.Speed = NumberRange.new(burst.speed * 0.4, burst.speed)
		particles.SpreadAngle = if burst.wide then Vector2.new(8, 8) else Vector2.new(180, 180)
		particles.EmissionDirection = if burst.wide then Enum.NormalId.Bottom else Enum.NormalId.Top
		particles.Acceleration = Vector3.new(0, -burst.fall, 0)
		particles.Drag = if burst.wide then 0 else 2.5
		particles.Rotation = NumberRange.new(0, 360)
		particles.RotSpeed = NumberRange.new(-180, 180)
		particles.Rate = 0
		particles.Parent = source
		table.insert(emitters, particles)
	end
	local glow = Instance.new("PointLight")
	glow.Color = burst.colors[1]
	glow.Brightness = 2
	glow.Range = 16
	glow.Shadows = false
	glow.Parent = source
	task.spawn(function()
		for round = 1, burst.repeats do
			if not burst.wide and round > 1 then
				-- each firework goes off somewhere new
				source.Position = at
					+ Vector3.new(math.random(-4, 4), burst.lift + math.random(-1, 2), math.random(-4, 4))
			end
			for _, particles in ipairs(emitters) do
				particles:Emit(burst.count)
			end
			task.wait(0.5)
		end
		glow.Enabled = false
		task.wait(burst.life + 0.5)
		source:Destroy()
	end)
end

-- Wears what a profile's `wearing` says (characters are handled at the table, not here).
function Looks.dress(character: Model, wearing: { [string]: string })
	Looks.setAura(character, wearing.aura)
	Looks.setHat(character, wearing.hat)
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
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = if hidden
			then Enum.HumanoidDisplayDistanceType.None
			else Enum.HumanoidDisplayDistanceType.Viewer
	end
end

return Looks
