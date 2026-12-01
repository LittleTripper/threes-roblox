--!strict
--[[
	Sfx — the screens' sound effects.

		Sfx.play("click")
		Sfx.play("coin", { speed = 1.2 })     -- higher
		Sfx.play("whoosh", { volume = 0.2 })

	Every play is a fresh copy, so sounds overlap and never cut each other off.
	They are Roblox's own built-in sounds: nothing to upload. Swap an id here to
	change a sound everywhere.
]]

local SoundService = game:GetService("SoundService")

export type SoundName = "click" | "tab" | "coin" | "whoosh" | "deny" | "pop" | "voice"

-- `clip`: only this many seconds from the start of the sound are played
type Spec = { id: string, volume: number, speed: number?, clip: number? }

local SOUNDS: { [SoundName]: Spec } = {
	click = { id = "rbxasset://sounds/clickfast.wav", volume = 0.35 },
	tab = { id = "rbxasset://sounds/switch.wav", volume = 0.3 },
	coin = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.3 },
	whoosh = { id = "rbxasset://sounds/swoosh.wav", volume = 0.18 },
	deny = { id = "rbxasset://sounds/bass.wav", volume = 0.4, speed = 1.4 },
	pop = { id = "rbxasset://sounds/snap.mp3", volume = 0.3, speed = 1.2 },
	-- one syllable of a character talking: the very start of a ping, so it is a short
	-- blip; played again and again at a pitch each letter picks
	voice = { id = "rbxasset://sounds/electronicpingshort.wav", volume = 0.22, speed = 0.62, clip = 0.085 },
}
local LONGEST_SECONDS = 6 -- a copy that never finished loading is removed after this

local folder = Instance.new("Folder")
folder.Name = "ThreesSfx"
folder.Parent = SoundService

local templates: { [string]: Sound } = {}
for name, spec in SOUNDS do
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = spec.id
	sound.Volume = spec.volume
	sound.PlaybackSpeed = spec.speed or 1
	if spec.clip then
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(0, spec.clip)
	end
	sound.Parent = folder
	templates[name] = sound
end

local Sfx = {}

function Sfx.play(name: SoundName, options: { speed: number?, volume: number? }?)
	local template = templates[name]
	if not template then
		return
	end
	local sound = template:Clone()
	if options and options.speed then
		sound.PlaybackSpeed = template.PlaybackSpeed * options.speed
	end
	if options and options.volume then
		sound.Volume = options.volume
	end
	sound.Parent = folder
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(LONGEST_SECONDS, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
	sound:Play()
end

return Sfx
