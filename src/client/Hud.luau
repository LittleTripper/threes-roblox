--!strict
--[[
	Hud — the few words on screen while you sit at a table.

	One short caption and one small tip at the bottom, a gold lesson line that
	appears the first time each rule comes up, and a button to stand up.
	Everything else the game says, it says with the cards, the light and the animals.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local WHITE = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(222, 180, 90)
local PANEL = Color3.fromRGB(30, 26, 26)

local LESSON_SECONDS = 4.2 -- how long a lesson line stays up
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

local lesson = textLabel(gui, UDim2.fromScale(0.2, 0.815), UDim2.fromScale(0.6, 0.036), 18, Enum.Font.GothamMedium)
lesson.TextColor3 = GOLD
lesson.TextTransparency = 1
lesson.TextStrokeTransparency = 1

local caption = textLabel(gui, UDim2.fromScale(0.25, 0.865), UDim2.fromScale(0.5, 0.06), 30, Enum.Font.GothamBold)
caption.TextStrokeTransparency = 0.2

local tip = textLabel(gui, UDim2.fromScale(0.25, 0.925), UDim2.fromScale(0.5, 0.034), 16, Enum.Font.Gotham)
tip.TextTransparency = 0.2
tip.TextStrokeTransparency = 0.5

local leaveButton = Instance.new("TextButton")
leaveButton.Name = "Leave"
leaveButton.Text = "X"
leaveButton.Position = UDim2.fromScale(0.012, 0.925)
leaveButton.Size = UDim2.fromScale(0.035, 0.06)
leaveButton.BackgroundColor3 = PANEL
leaveButton.TextColor3 = WHITE
leaveButton.Font = Enum.Font.GothamBold
leaveButton.TextScaled = true
local leaveCorner = Instance.new("UICorner")
leaveCorner.CornerRadius = UDim.new(0.4, 0)
leaveCorner.Parent = leaveButton
local leaveLimit = Instance.new("UITextSizeConstraint")
leaveLimit.MaxTextSize = 16
leaveLimit.MinTextSize = 8
leaveLimit.Parent = leaveButton
local leavePadding = Instance.new("UIPadding")
leavePadding.PaddingTop = UDim.new(0.2, 0)
leavePadding.PaddingBottom = UDim.new(0.2, 0)
leavePadding.PaddingLeft = UDim.new(0.06, 0)
leavePadding.PaddingRight = UDim.new(0.06, 0)
leavePadding.Parent = leaveButton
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

-- Shows a one-line lesson the first time `key` comes up this session; later calls do nothing.
function Hud.teach(key: string, text: string)
	if taught[key] then
		return
	end
	taught[key] = true
	lessonToken += 1
	local token = lessonToken
	lesson.Text = text
	TweenService:Create(lesson, LESSON_FADE_IN, { TextTransparency = 0, TextStrokeTransparency = 0.5 }):Play()
	task.delay(LESSON_SECONDS, function()
		if lessonToken == token then
			TweenService:Create(lesson, LESSON_FADE_OUT, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

return Hud
