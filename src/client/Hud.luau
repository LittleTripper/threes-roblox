--!strict
--[[
	Hud — the few words on screen while you sit at a table.

	One short caption and one small tip at the bottom, a gold line on a dark plate
	(a lesson the first time each rule comes up, or why a tap did nothing), and a
	button to stand up.
	Everything else the game says, it says with the cards, the light and the animals.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local WHITE = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(222, 180, 90)
local PANEL = Color3.fromRGB(30, 26, 26)

local LESSON_SECONDS = 6 -- how long a lesson line stays up: long enough for a new reader
local NOTE_SECONDS = 2.5
local LESSON_HEIGHT = 32
local LESSON_PLATE = 0.18 -- how see-through the plate behind a lesson is
local LESSON_FADE_IN = TweenInfo.new(0.25)
local LESSON_FADE_OUT = TweenInfo.new(0.6)

local Hud = {}

-- Called when the player presses the stand-up button.
Hud.onLeave = nil :: (() -> ())?

local function textLabel(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	maxTextSize: number,
	font: Enum.Font
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = size
	label.Font = font
	label.TextColor3 = WHITE
	label.TextScaled = true
	label.Text = ""
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxTextSize
	limit.MinTextSize = 8
	limit.Parent = label
	label.Parent = parent
	return label
end

local gui = Instance.new("ScreenGui")
gui.Name = "ThreesHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false

-- a soft shade along the bottom so the caption reads over pale cards
local shade = Instance.new("Frame")
shade.Name = "CaptionShade"
shade.AnchorPoint = Vector2.new(0.5, 1)
shade.Position = UDim2.fromScale(0.5, 1)
shade.Size = UDim2.fromScale(1, 0.26)
shade.BackgroundColor3 = Color3.new(0, 0, 0)
shade.BorderSizePixel = 0
shade.ZIndex = 0
shade.Parent = gui
local shadeGradient = Instance.new("UIGradient")
shadeGradient.Rotation = 90
shadeGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.55, 0.5),
	NumberSequenceKeypoint.new(1, 0.25),
})
shadeGradient.Parent = shade

-- the lesson line sits on its own dark plate: it appears over the hand, where cards are pale
local lessonPlate = Instance.new("Frame")
lessonPlate.Name = "Lesson"
lessonPlate.AnchorPoint = Vector2.new(0.5, 1)
lessonPlate.Position = UDim2.fromScale(0.5, 0.85)
lessonPlate.Size = UDim2.fromOffset(0, LESSON_HEIGHT)
lessonPlate.AutomaticSize = Enum.AutomaticSize.X
lessonPlate.BackgroundColor3 = PANEL
lessonPlate.BackgroundTransparency = 1
lessonPlate.BorderSizePixel = 0
lessonPlate.Parent = gui
local lessonCorner = Instance.new("UICorner")
lessonCorner.CornerRadius = UDim.new(0.5, 0)
lessonCorner.Parent = lessonPlate
local lessonPadding = Instance.new("UIPadding")
lessonPadding.PaddingLeft = UDim.new(0, 16)
lessonPadding.PaddingRight = UDim.new(0, 16)
lessonPadding.Parent = lessonPlate
local lesson = Instance.new("TextLabel")
lesson.BackgroundTransparency = 1
lesson.Size = UDim2.fromScale(0, 1)
lesson.AutomaticSize = Enum.AutomaticSize.X
lesson.Font = Enum.Font.GothamMedium
lesson.TextSize = 17
lesson.TextColor3 = GOLD
lesson.TextTransparency = 1
lesson.Text = ""
lesson.Parent = lessonPlate

local caption = textLabel(gui, UDim2.fromScale(0.2, 0.855), UDim2.fromScale(0.6, 0.07), 30, Enum.Font.GothamBold)
caption.TextStrokeTransparency = 0.2

local tip = textLabel(gui, UDim2.fromScale(0.15, 0.925), UDim2.fromScale(0.7, 0.045), 16, Enum.Font.Gotham)
tip.TextTransparency = 0.2
tip.TextStrokeTransparency = 0.5

local leaveButton = Instance.new("TextButton")
leaveButton.Name = "Leave"
leaveButton.Text = "X"
-- a fixed size, so it is a full thumb's width on a phone too
leaveButton.AnchorPoint = Vector2.new(0, 1)
leaveButton.Position = UDim2.new(0, 16, 1, -14)
leaveButton.Size = UDim2.fromOffset(44, 44)
leaveButton.BackgroundTransparency = 0.25
leaveButton.BackgroundColor3 = PANEL
leaveButton.TextColor3 = WHITE
leaveButton.Font = Enum.Font.GothamBold
leaveButton.TextScaled = true
local leaveCorner = Instance.new("UICorner")
leaveCorner.CornerRadius = UDim.new(0.5, 0)
leaveCorner.Parent = leaveButton
local leaveLimit = Instance.new("UITextSizeConstraint")
leaveLimit.MaxTextSize = 18
leaveLimit.MinTextSize = 8
leaveLimit.Parent = leaveButton
leaveButton.Parent = gui
leaveButton.Activated:Connect(function()
	if Hud.onLeave then
		Hud.onLeave()
	end
end)

gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

function Hud.setVisible(visible: boolean)
	gui.Enabled = visible
end

-- The big line (a few words, upper case) and the small line under it.
function Hud.setCaption(text: string, smallText: string?)
	caption.Text = text
	tip.Text = smallText or ""
end

local taught: { [string]: boolean } = {}
local lessonToken = 0

local function showOnPlate(text: string, seconds: number)
	lessonToken += 1
	local token = lessonToken
	lesson.Text = text
	TweenService:Create(lesson, LESSON_FADE_IN, { TextTransparency = 0 }):Play()
	TweenService:Create(lessonPlate, LESSON_FADE_IN, { BackgroundTransparency = LESSON_PLATE }):Play()
	task.delay(seconds, function()
		if lessonToken == token then
			TweenService:Create(lesson, LESSON_FADE_OUT, { TextTransparency = 1 }):Play()
			TweenService:Create(lessonPlate, LESSON_FADE_OUT, { BackgroundTransparency = 1 }):Play()
		end
	end)
end

-- Shows a one-line lesson the first time `key` comes up this session; later calls do nothing.
function Hud.teach(key: string, text: string)
	if taught[key] then
		return
	end
	taught[key] = true
	showOnPlate(text, LESSON_SECONDS)
end

-- Shows a short line every time it is called: why a tap did nothing.
function Hud.note(text: string)
	showOnPlate(text, NOTE_SECONDS)
end

return Hud
