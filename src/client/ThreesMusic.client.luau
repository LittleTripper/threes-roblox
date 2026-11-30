--!strict
--[[
	ThreesMusic — the music under the game.

	Two moods, each with its own short playlist: slow jazz while you walk the square
	and the club, and something quicker once you are sat at a card table. Changing
	mood fades one out and the other in; the one you left is paused, so coming back
	picks its tune up where it stopped.

	Nothing plays until the spawn-in screen has lifted. A player turns the music off
	with the `MusicOff` attribute on their Player (the menu's MUSIC button sets it).

	The tunes are from Roblox's licensed music library (Creator Store audio), which
	any experience may play. To change one, change its id in TRACKS.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

type Mood = "lobby" | "table"

local TRACKS: { [Mood]: { number } } = {
	lobby = {
		109558786368038, -- The Saxophone Stayed Late
		81972581156700, -- Amber Midnight Cocktail Reflections
		119910164021534, -- Relaxing Lounge
	},
	table = {
		9042742736, -- Heading Home (APM, big band)
		1837895425, -- The Vibe Is Right Tonight (APM)
	},
}
local LOUDEST: { [Mood]: number } = { lobby = 0.28, table = 0.22 } -- under the sound effects, never over them
local FADE_SECONDS = 1.6
local INTRO_WAIT_SECONDS = 15 -- start anyway if the spawn-in screen never reports

local player = Players.LocalPlayer

type Deck = { sound: Sound, mood: Mood, index: number, started: boolean }

local group = Instance.new("SoundGroup")
group.Name = "ThreesMusic"
group.Parent = SoundService

local function deck(mood: Mood): Deck
	local sound = Instance.new("Sound")
	sound.Name = "Music_" .. mood
	sound.Volume = 0
	sound.SoundGroup = group
	sound.Parent = group
	local list = TRACKS[mood]
	local this: Deck = { sound = sound, mood = mood, index = math.random(1, #list), started = false }
	local function cue()
		sound.SoundId = "rbxassetid://" .. list[this.index]
		sound.TimePosition = 0
	end
	cue()
	-- a playlist, not a loop: when a tune ends the next begins
	sound.Ended:Connect(function()
		this.index = this.index % #list + 1
		cue()
		sound:Play()
	end)
	return this
end

local decks: { [Mood]: Deck } = { lobby = deck("lobby"), table = deck("table") }

local function mood(): Mood
	return if player:GetAttribute("AtTable") == true then "table" else "lobby"
end

local waited = 0
while not player:GetAttribute("IntroDone") and waited < INTRO_WAIT_SECONDS do
	waited += task.wait(0.25)
end

-- Volumes are walked toward their targets every frame; a tween would stall whenever
-- no frame is drawn.
RunService.Heartbeat:Connect(function(dt: number)
	local now = mood()
	local off = player:GetAttribute("MusicOff") == true
	for _, this in decks do
		local sound = this.sound
		local loudest = LOUDEST[this.mood]
		local target = if this.mood == now and not off then loudest else 0
		local step = loudest * dt / FADE_SECONDS
		if sound.Volume < target then
			sound.Volume = math.min(target, sound.Volume + step)
			if not sound.IsPlaying then
				if this.started then
					sound:Resume()
				else
					this.started = true
					sound:Play()
				end
			end
		elseif sound.Volume > target then
			sound.Volume = math.max(target, sound.Volume - step)
			if sound.Volume == 0 and sound.IsPlaying then
				sound:Pause()
			end
		end
	end
end)
