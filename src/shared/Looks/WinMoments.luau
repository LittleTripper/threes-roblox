--!strict
--[[
	WinMoments — the burst that plays over a table when its wearer wins.
]]

local Common = require(script.Parent.Common)

local WinMoments = {}

local SPARKLE = Common.SPARKLE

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
function WinMoments.play(parent: Instance, at: Vector3, id: string?)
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

return WinMoments
