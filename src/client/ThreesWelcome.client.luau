--!strict
--[[
	ThreesWelcome — one line of help when you arrive in the square, then it
	gets out of the way. The square's own signs do the rest. It waits for the
	intro (ReplicatedFirst.ThreesIntro) to lift, so it is not spent behind it,
	and it leaves at once if you sit at a table while it is showing.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local TEXT = "Play cards at THREES  ·  Dress up at WARDROBE"
local SHOW_SECONDS = 9
local INTRO_WAIT_SECONDS = 15 -- if the intro never reports, carry on anyway
local FADE = TweenInfo.new(1.2)
local QUICK_FADE = TweenInfo.new(0.15) -- when something else needs the space
local TOUR_START_SECONDS = 2 -- long enough for a first-visit tour to have begun
local QUIET_SECONDS = 1.5 -- the screen must have been free of tour, practice and table this long

local gui = Instance.new("ScreenGui")
gui.Name = "ThreesWelcome"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2

local line = Instance.new("TextLabel")
line.AnchorPoint = Vector2.new(0.5, 1)
line.Position = UDim2.new(0.5, 0, 1, -28)
line.Size = UDim2.new(0.8, 0, 0, 22)
line.BackgroundTransparency = 1
line.Text = TEXT
line.TextColor3 = Color3.fromRGB(244, 232, 208)
line.TextStrokeTransparency = 0.4
line.TextScaled = true
line.Font = Enum.Font.GothamMedium
line.TextTransparency = 1
line.Parent = gui
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local player = Players.LocalPlayer

-- Is something else using the screen that this line should not be drawn over?
local function busy(): boolean
	return player:GetAttribute("Onboarding") == true -- the tour and the practice game, and the gap between them
		or player:GetAttribute("TourActive") == true
		or player:GetAttribute("PracticeActive") == true
		or player:GetAttribute("AtTable") == true
end

local waited = 0
while not player:GetAttribute("IntroDone") and waited < INTRO_WAIT_SECONDS do
	waited += task.wait(0.2)
end
-- a first visit gets the tour first; this line waits its turn
task.wait(TOUR_START_SECONDS)
local clear = 0
while clear < QUIET_SECONDS do
	local passed = task.wait(0.2) -- always: a loop that did not wait would freeze the game
	clear = if busy() then 0 else clear + passed
end

TweenService:Create(line, FADE, { TextTransparency = 0 }):Play()
-- shown for a while, but gone at once if you sit down at a table (or start practising):
-- the table's own words go where this line is
local shown, interrupted = 0, false
while shown < SHOW_SECONDS and not interrupted do
	shown += task.wait(0.1)
	interrupted = busy()
end
local leave = if interrupted then QUICK_FADE else FADE
TweenService:Create(line, leave, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
task.wait(leave.Time + 0.1)
gui:Destroy()
