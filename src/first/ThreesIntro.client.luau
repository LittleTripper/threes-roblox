--!strict
--[[
	ThreesIntro — what you see while the game arrives.

	Runs from ReplicatedFirst, so it is on screen before anything else: black, the
	game's name fading up with one rule of the game under it, then the square
	revealed once it has loaded and your character is standing in it. Sets the
	player's `IntroDone` attribute when the square can be seen, which is what the
	arrival line waits for.
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

local GOLD = Color3.fromRGB(232, 196, 110)
local CREAM = Color3.fromRGB(244, 232, 208)
local WINE = Color3.fromRGB(84, 22, 30)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

local LEAST_SECONDS = 3.5 -- the name is up at least this long: time to read it, and for the lamps to light
local MOST_SECONDS = 12 -- and the square is shown by now even if something never loads
local FADE_IN = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FADE_OUT = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local REVEAL = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

-- one of these shows under the name: the three cards worth knowing before you sit down
local TIPS = {
	"A 2 goes on anything.",
	"After a 7, play a 7 or lower.",
	"A 10 clears the pile.",
}

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "ThreesIntro"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 100 -- over everything, the top bar included

local black = Instance.new("Frame")
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new(0, 0, 0)
black.BorderSizePixel = 0
black.Parent = gui

-- the chip from the corner counter, big: a wine disc with a gold edge and a 3 on it
local chip = Instance.new("Frame")
chip.AnchorPoint = Vector2.new(0.5, 0.5)
chip.Position = UDim2.fromScale(0.5, 0.36)
chip.Size = UDim2.fromScale(0.16, 0.16)
chip.SizeConstraint = Enum.SizeConstraint.RelativeYY
chip.BackgroundColor3 = WINE
chip.BackgroundTransparency = 1
chip.BorderSizePixel = 0
chip.Parent = black
local chipRound = Instance.new("UICorner")
chipRound.CornerRadius = UDim.new(0.5, 0)
chipRound.Parent = chip
local chipEdge = Instance.new("UIStroke")
chipEdge.Color = GOLD
chipEdge.Thickness = 3
chipEdge.Transparency = 1
chipEdge.Parent = chip

local function label(parent: Instance, text: string, font: Font, color: Color3): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.Text = text
	item.FontFace = font
	item.TextColor3 = color
	item.TextScaled = true
	item.TextTransparency = 1
	item.Parent = parent
	return item
end

local three = label(chip, "3", SERIF, GOLD)
three.AnchorPoint = Vector2.new(0.5, 0.5)
three.Position = UDim2.fromScale(0.5, 0.48)
three.Size = UDim2.fromScale(0.62, 0.62)

local name = label(black, "THREES", SERIF, GOLD)
name.AnchorPoint = Vector2.new(0.5, 0.5)
name.Position = UDim2.fromScale(0.5, 0.56)
name.Size = UDim2.fromScale(0.6, 0.11)

local tip = label(black, TIPS[Random.new():NextInteger(1, #TIPS)], Font.fromEnum(Enum.Font.GothamMedium), CREAM)
tip.AnchorPoint = Vector2.new(0.5, 0.5)
tip.Position = UDim2.fromScale(0.5, 0.68)
tip.Size = UDim2.fromScale(0.7, 0.034)

gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

local started = os.clock()
TweenService:Create(chip, FADE_IN, { BackgroundTransparency = 0 }):Play()
TweenService:Create(chipEdge, FADE_IN, { Transparency = 0 }):Play()
TweenService:Create(three, FADE_IN, { TextTransparency = 0 }):Play()
task.delay(0.25, function()
	TweenService:Create(name, FADE_IN, { TextTransparency = 0 }):Play()
end)
task.delay(0.7, function()
	TweenService:Create(tip, FADE_IN, { TextTransparency = 0.25 }):Play()
end)

-- ready when the place has arrived, the square's pieces are in memory and you are standing in it
local ready = false
task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	local character = player.Character or player.CharacterAdded:Wait()
	character:WaitForChild("HumanoidRootPart", MOST_SECONDS)
	local lobby = workspace:WaitForChild("ThreesLobby", MOST_SECONDS)
	if lobby then
		pcall(function()
			ContentProvider:PreloadAsync({ lobby })
		end)
	end
	ready = true
end)
while not ready and os.clock() - started < MOST_SECONDS do
	task.wait(0.1)
end
local shown = os.clock() - started
if shown < LEAST_SECONDS then
	task.wait(LEAST_SECONDS - shown)
end

-- the words go first, then the black lifts off the square
TweenService:Create(chip, FADE_OUT, { BackgroundTransparency = 1 }):Play()
TweenService:Create(chipEdge, FADE_OUT, { Transparency = 1 }):Play()
for _, item in { three, name, tip } do
	TweenService:Create(item, FADE_OUT, { TextTransparency = 1 }):Play()
end
task.wait(FADE_OUT.Time)
player:SetAttribute("IntroDone", true)
TweenService:Create(black, REVEAL, { BackgroundTransparency = 1 }):Play()
-- Removed on a timer, not when the fade reports finishing: a fade only moves while frames
-- are being drawn, and a black screen that never leaves is the worst thing this could do.
task.wait(REVEAL.Time + 0.2)
gui:Destroy()
