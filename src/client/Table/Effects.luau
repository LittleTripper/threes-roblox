--!strict
--[[
	Effects — the big moments: lightning for a 10, a shockwave for four of a kind
	or a win, the pile blown off the table, and the sound of a card being thrown.
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Scene = require(script.Parent.Scene)

local CARD_SOUND_ID = "rbxassetid://9113578399"
local BOLT_COLOR = Color3.fromRGB(255, 244, 150)
local BOLT_GLOW = Color3.fromRGB(255, 240, 170)
local BOLT_FLASH = Color3.fromRGB(255, 250, 210)
local LAMP_OUT_SECONDS = 0.45 -- the hanging lamp cuts out while lightning strikes
local STRIKES = 2
local BOLT_SEGMENTS = 9
local BLOWN_CARD_SECONDS = 3.2

local Effects = {}

-- Set by TableView: shakes the camera by `amount` studs for `seconds`.
Effects.shake = nil :: ((amount: number, seconds: number) -> ())?

local flashEffect: ColorCorrectionEffect? = nil
local cardSound: Sound? = nil

local function shake(amount: number, seconds: number)
	if Effects.shake then
		Effects.shake(amount, seconds)
	end
end

local function flashLayer(): ColorCorrectionEffect
	local existing = flashEffect
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("ColorCorrectionEffect")
	created.Name = "ThreesFlash"
	created.Parent = Lighting
	flashEffect = created
	return created
end

local function flash(color: Color3, strength: number)
	local effect = flashLayer()
	effect.TintColor = color
	effect.Brightness = strength
	TweenService:Create(effect, TweenInfo.new(0.5), { Brightness = 0, TintColor = Color3.new(1, 1, 1) }):Play()
end

-- An anchored, untouchable part for a moment's decoration.
local function ghost(size: Vector3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	return part
end

-- Short cues from Roblox's own built-in sounds (nothing to upload).
local CUES: { [string]: { id: string, volume: number } } = {
	yourTurn = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.18 },
	clear = { id = "rbxasset://sounds/swoosh.wav", volume = 0.4 },
	win = { id = "rbxasset://sounds/victory.wav", volume = 0.35 },
}
local cues: { [string]: Sound } = {}

-- Plays a named cue: "yourTurn", "clear" or "win".
function Effects.cue(name: string)
	local cue = CUES[name]
	if not cue then
		return
	end
	local sound = cues[name]
	if not sound then
		local created = Instance.new("Sound")
		created.Name = "ThreesCue_" .. name
		created.SoundId = cue.id
		created.Volume = cue.volume
		created.Parent = SoundService
		cues[name] = created
		sound = created
	end
	sound:Play()
end

local function cardSoundTemplate(): Sound
	local existing = cardSound
	if existing then
		return existing
	end
	local created = Instance.new("Sound")
	created.Name = "ThreesCardSlide"
	created.SoundId = CARD_SOUND_ID
	created.Volume = 0.3
	created.Parent = SoundService
	cardSound = created
	return created
end

-- The slide-and-slap of a card landing, at a slightly different pitch each time.
function Effects.cardSound()
	local sound = cardSoundTemplate():Clone()
	sound.PlaybackSpeed = 1.5 + math.random() * 0.4
	sound.Parent = workspace
	sound:Play()
	Debris:AddItem(sound, 2)
end

-- Two jagged bolts from the hanging lamp down to `target`. Yields while they strike.
function Effects.lightning(target: Vector3)
	local tableModel = Scene.tableModel
	local lamp = tableModel and tableModel:FindFirstChild("LampLight")
	if lamp then
		for _, child in ipairs(lamp:GetChildren()) do
			if child:IsA("Light") then
				child.Enabled = false
				task.delay(LAMP_OUT_SECONDS, function()
					child.Enabled = true
				end)
			end
		end
	end
	local top = if lamp and lamp:IsA("BasePart") then lamp.Position else (Scene.origin * CFrame.new(0, 9, 0)).Position
	for strike = 1, STRIKES do
		local points = { top }
		for i = 1, BOLT_SEGMENTS - 1 do
			local a = i / BOLT_SEGMENTS
			local stray = Vector3.new(math.random(-20, 20) / 10, 0, math.random(-20, 20) / 10)
			table.insert(points, top:Lerp(target, a) + stray * math.sin(a * math.pi) * 0.9)
		end
		table.insert(points, target)
		for i = 1, #points - 1 do
			local from, to = points[i], points[i + 1]
			local bolt = ghost(Vector3.new(0.22, 0.22, (to - from).Magnitude + 0.15))
			bolt.Material = Enum.Material.Neon
			bolt.Color = BOLT_COLOR
			bolt.CFrame = CFrame.lookAt((from + to) / 2, to)
			bolt.Parent = Scene.fxFolder
			Debris:AddItem(bolt, 0.16)
		end
		local glow = ghost(Vector3.one)
		glow.Transparency = 1
		glow.Position = target + Vector3.new(0, 2, 0)
		local light = Instance.new("PointLight")
		light.Brightness = 3
		light.Range = 45
		light.Color = BOLT_GLOW
		light.Parent = glow
		glow.Parent = Scene.fxFolder
		Debris:AddItem(glow, 0.2)
		if strike == 1 then
			flash(BOLT_FLASH, 0.07)
		end
		shake(0.5, 0.3)
		task.wait(0.13)
	end
end

-- A ball of light bursting outward from `target`.
function Effects.shockwave(target: Vector3, color: Color3)
	local ring = ghost(Vector3.one)
	ring.Shape = Enum.PartType.Ball
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.25
	ring.Position = target
	ring.Parent = Scene.fxFolder
	TweenService:Create(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(22, 22, 22),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.6)
	flash(color, 0.1)
	shake(0.7, 0.45)
end

-- Throws these cards off the table, tumbling. They are real physics objects for a
-- few seconds, then gone.
function Effects.blowAway(cards: { BasePart })
	local centre = (Scene.yourFrame() * CFrame.new(1, 0, -0.3)).Position
	for _, part in ipairs(cards) do
		local away = (part.Position - centre) * Vector3.new(1, 0, 1)
		if away.Magnitude < 0.1 then
			away = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5)
		end
		local angle = math.random() * math.pi * 2
		local direction = (away.Unit + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 1.4).Unit
		part.Parent = Scene.fxFolder
		part.Anchored = false
		part.CanCollide = true
		part.AssemblyLinearVelocity = direction * math.random(28, 48) + Vector3.new(0, math.random(26, 44), 0)
		part.AssemblyAngularVelocity = Vector3.new(math.random(-25, 25), math.random(-25, 25), math.random(-25, 25))
		Debris:AddItem(part, BLOWN_CARD_SECONDS)
	end
end

return Effects
