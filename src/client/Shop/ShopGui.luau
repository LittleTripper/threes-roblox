--!strict
--[[
	ShopGui — everything the shop draws on the screen.

	Always there: your chips in the corner (tap to open the shop). While the shop
	is open: tabs, a row of item cards, the name of what you are looking at and
	one button that says what tapping it will do. This module only draws and
	reports taps; ShopController decides what they mean.
]]

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local ShopGui = {}

export type Card = {
	id: string,
	title: string,
	tag: string, -- the line under the title: a price, OWNED, WEARING
	tagColor: Color3,
	swatch: Color3,
}

local GOLD = Color3.fromRGB(226, 184, 84)
local CREAM = Color3.fromRGB(244, 232, 208)
local WINE = Color3.fromRGB(46, 16, 22)
local PANEL = Color3.fromRGB(24, 12, 16)
local MUTED = Color3.fromRGB(170, 150, 130)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SANS = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local QUICK = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SLIDE = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local PANEL_HEIGHT = 206
local SHOW_EARNINGS_SECONDS = 6

ShopGui.GOLD = GOLD
ShopGui.CREAM = CREAM
ShopGui.MUTED = MUTED

ShopGui.onOpen = nil :: (() -> ())?
ShopGui.onClose = nil :: (() -> ())?
ShopGui.onTab = nil :: ((key: string) -> ())?
ShopGui.onCard = nil :: ((id: string) -> ())?
ShopGui.onAction = nil :: (() -> ())?

local function corner(parent: Instance, radius: number)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, radius)
	round.Parent = parent
end

local function stroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local line = Instance.new("UIStroke")
	line.Color = color
	line.Thickness = thickness
	line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	line.Parent = parent
	return line
end

local function label(parent: Instance, text: string, font: Font, color: Color3, size: UDim2, position: UDim2): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.Text = text
	item.FontFace = font
	item.TextColor3 = color
	item.TextScaled = true
	item.Size = size
	item.Position = position
	item.Parent = parent
	return item
end

local function button(parent: Instance, size: UDim2, position: UDim2, color: Color3): TextButton
	local item = Instance.new("TextButton")
	item.AutoButtonColor = false
	item.Text = ""
	item.BackgroundColor3 = color
	item.Size = size
	item.Position = position
	item.Parent = parent
	return item
end

local function sound(id: string, volume: number): Sound
	local item = Instance.new("Sound")
	item.SoundId = id
	item.Volume = volume
	item.Parent = SoundService
	return item
end

-- Roblox's own built-in sounds: nothing to upload
local clickSound = sound("rbxasset://sounds/clickfast.wav", 0.35)
local chipSound = sound("rbxasset://sounds/electronicpingshort.wav", 0.3)

-- A button answers the press at once: it dips, then springs back.
local function springy(item: GuiButton, onTap: () -> ())
	local scale = Instance.new("UIScale")
	scale.Parent = item
	item.MouseButton1Down:Connect(function()
		clickSound:Play()
		TweenService:Create(scale, TweenInfo.new(0.06), { Scale = 0.94 }):Play()
	end)
	item.MouseButton1Up:Connect(function()
		TweenService:Create(scale, QUICK, { Scale = 1 }):Play()
	end)
	item.MouseLeave:Connect(function()
		TweenService:Create(scale, QUICK, { Scale = 1 }):Play()
	end)
	item.Activated:Connect(onTap)
end

local gui = Instance.new("ScreenGui")
gui.Name = "ThreesShop"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 5
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

-- chips, top left under Roblox's own buttons
-- (each scaled piece sits in a holder, because a button's own UIScale is its press spring)
local function holder(name: string, anchor: Vector2, position: UDim2): (Frame, UIScale)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = anchor
	frame.Position = position
	frame.Size = UDim2.fromOffset(0, 0)
	frame.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	return frame, scale
end

local purseHolder, purseFit = holder("PurseHolder", Vector2.zero, UDim2.fromOffset(16, 62))
local purse = button(purseHolder, UDim2.fromOffset(150, 42), UDim2.new(), PANEL)
purse.Name = "Purse"
purse.BackgroundTransparency = 0.2
corner(purse, 21)
stroke(purse, GOLD, 1.5).Transparency = 0.3
local coin = Instance.new("Frame")
coin.Size = UDim2.fromOffset(28, 28)
coin.Position = UDim2.fromOffset(8, 7)
coin.BackgroundColor3 = GOLD
coin.Parent = purse
corner(coin, 14)
stroke(coin, CREAM, 2)
label(coin, "3", SERIF, WINE, UDim2.fromScale(0.7, 0.7), UDim2.fromScale(0.15, 0.15))
local chipCount = label(purse, "0", SANS, CREAM, UDim2.new(1, -78, 0, 22), UDim2.fromOffset(44, 10))
chipCount.TextXAlignment = Enum.TextXAlignment.Left
local plus = label(purse, "+", SANS, GOLD, UDim2.fromOffset(24, 24), UDim2.new(1, -30, 0, 8))
springy(purse, function()
	if ShopGui.onOpen then
		ShopGui.onOpen()
	end
end)

-- the fade that covers the cut into and out of the shop
local fade = Instance.new("Frame")
fade.Size = UDim2.fromScale(1, 1)
fade.BackgroundColor3 = Color3.new(0, 0, 0)
fade.BackgroundTransparency = 1
fade.ZIndex = 20
fade.Active = false
fade.Parent = gui

-- everything below only shows while the shop is open
local openLayer = Instance.new("Frame")
openLayer.Size = UDim2.fromScale(1, 1)
openLayer.Name = "Open"
openLayer.BackgroundTransparency = 1
openLayer.Visible = false
openLayer.Parent = gui

-- what you are looking at: just above the panel, on the right, over the button it explains
local focusHolder, focusFit = holder("FocusHolder", Vector2.new(1, 1), UDim2.new(1, -16, 1, -PANEL_HEIGHT - 10))
focusHolder.Parent = openLayer
local title = label(focusHolder, "", SERIF, CREAM, UDim2.fromOffset(300, 40), UDim2.fromOffset(-300, -64))
title.TextXAlignment = Enum.TextXAlignment.Right
title.TextStrokeTransparency = 0.5
local subtitle = label(focusHolder, "", SANS, GOLD, UDim2.fromOffset(300, 16), UDim2.fromOffset(-300, -20))
subtitle.TextXAlignment = Enum.TextXAlignment.Right

local closeHolder, closeFit = holder("CloseHolder", Vector2.new(1, 0), UDim2.new(1, -16, 0, 60))
closeHolder.Parent = openLayer
local close = button(closeHolder, UDim2.fromOffset(46, 46), UDim2.fromOffset(-46, 0), PANEL)
close.Name = "Close"
close.BackgroundTransparency = 0.2
corner(close, 23)
stroke(close, GOLD, 1.5).Transparency = 0.3
label(close, "X", SANS, CREAM, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.25, 0.25))
springy(close, function()
	if ShopGui.onClose then
		ShopGui.onClose()
	end
end)

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0, 1)
panel.Size = UDim2.new(1, 0, 0, PANEL_HEIGHT)
panel.Position = UDim2.new(0, 0, 1, PANEL_HEIGHT)
local panelFit = Instance.new("UIScale")
panelFit.Parent = panel
panel.Name = "Panel"
panel.BackgroundColor3 = PANEL
panel.BackgroundTransparency = 0.12
panel.BorderSizePixel = 0
panel.Parent = openLayer
local panelEdge = Instance.new("Frame")
panelEdge.Size = UDim2.new(1, 0, 0, 2)
panelEdge.BackgroundColor3 = GOLD
panelEdge.BackgroundTransparency = 0.4
panelEdge.BorderSizePixel = 0
panelEdge.Parent = panel

local tabRow = Instance.new("Frame")
tabRow.Size = UDim2.new(1, -32, 0, 44)
tabRow.Position = UDim2.fromOffset(16, 10)
tabRow.Name = "Tabs"
tabRow.BackgroundTransparency = 1
tabRow.Parent = panel
local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 8)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Parent = tabRow

local cardRow = Instance.new("ScrollingFrame")
cardRow.Size = UDim2.new(1, -230, 0, 128)
cardRow.Position = UDim2.fromOffset(16, 66)
cardRow.Name = "Cards"
cardRow.BackgroundTransparency = 1
cardRow.BorderSizePixel = 0
cardRow.ScrollBarThickness = 3
cardRow.ScrollBarImageColor3 = GOLD
cardRow.ScrollingDirection = Enum.ScrollingDirection.X
cardRow.AutomaticCanvasSize = Enum.AutomaticSize.X
cardRow.CanvasSize = UDim2.new()
cardRow.Parent = panel
local cardLayout = Instance.new("UIListLayout")
cardLayout.FillDirection = Enum.FillDirection.Horizontal
cardLayout.Padding = UDim.new(0, 10)
cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
cardLayout.VerticalAlignment = Enum.VerticalAlignment.Center
cardLayout.Parent = cardRow
local cardPadding = Instance.new("UIPadding")
cardPadding.PaddingLeft = UDim.new(0, 3)
cardPadding.PaddingRight = UDim.new(0, 3)
cardPadding.Parent = cardRow

local action = button(panel, UDim2.fromOffset(186, 64), UDim2.new(1, -202, 0, 98), GOLD)
action.Name = "Action"
corner(action, 14)
local actionText = label(action, "", SANS, WINE, UDim2.new(1, -24, 0, 26), UDim2.fromOffset(12, 19))
springy(action, function()
	if ShopGui.onAction then
		ShopGui.onAction()
	end
end)

local atTable = false
local tabButtons: { [string]: TextButton } = {}
local cardButtons: { [string]: TextButton } = {}

-- Shrinks everything to fit small screens: the layout is drawn for a 620-point-tall window.
local function fit()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local view = camera.ViewportSize
	local scale = math.clamp(math.min(view.X / 1000, view.Y / 620), 0.8, 1.15)
	-- the two buttons you must be able to hit with a thumb never shrink far
	purseFit.Scale = math.max(scale, 0.9)
	closeFit.Scale = math.max(scale, 0.9)
	focusFit.Scale = scale
	panelFit.Scale = scale
	-- a scaled frame's own width shrinks too, so ask for more to still span the screen
	panel.Size = UDim2.new(1 / scale, 0, 0, PANEL_HEIGHT)
	focusHolder.Position = UDim2.new(1, -16, 1, -(PANEL_HEIGHT + 10) * scale)
end

fit()
local viewCamera = workspace.CurrentCamera
if viewCamera then
	viewCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end

function ShopGui.setChips(amount: number)
	chipCount.Text = tostring(amount)
end

-- A gold "+50" that rises from your chips and fades.
function ShopGui.toast(text: string)
	if atTable then
		purseHolder.Visible = true
		task.delay(SHOW_EARNINGS_SECONDS, function()
			purseHolder.Visible = not atTable
		end)
	end
	local note = label(purseHolder, text, SANS, GOLD, UDim2.fromOffset(150, 30), UDim2.fromOffset(0, 46))
	note.TextStrokeTransparency = 0.4
	local rise = TweenService:Create(note, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(0, 88),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	rise.Completed:Connect(function()
		note:Destroy()
	end)
	rise:Play()
	chipSound:Play()
	-- the coin gives a little flip
	coin.Rotation = -40
	TweenService:Create(coin, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Rotation = 0 })
		:Play()
end

-- Fades to black, runs `during`, then fades back in. Yields.
function ShopGui.cut(during: () -> ())
	local out = TweenService:Create(fade, TweenInfo.new(0.2), { BackgroundTransparency = 0 })
	out:Play()
	out.Completed:Wait()
	during()
	TweenService:Create(fade, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
end

function ShopGui.setOpen(isOpen: boolean)
	purse.Active = not isOpen
	plus.Visible = not isOpen
	if isOpen then
		openLayer.Visible = true
		panel.Position = UDim2.new(0, 0, 1, PANEL_HEIGHT)
		TweenService:Create(panel, SLIDE, { Position = UDim2.new(0, 0, 1, 0) }):Play()
	else
		openLayer.Visible = false
	end
end

-- Whether the chips button may open the shop (not while you are at a card table).
function ShopGui.setCanOpen(canOpen: boolean)
	atTable = not canOpen
	purse.Active = canOpen
	plus.Visible = canOpen
	purseHolder.Visible = canOpen -- at the table the chips step aside; they come back when you earn some
end

function ShopGui.setTabs(tabs: { { key: string, text: string } })
	for order, tab in ipairs(tabs) do
		local item = button(tabRow, UDim2.fromOffset(132, 44), UDim2.new(), WINE)
		item.Name = "Tab_" .. tab.key
		item.LayoutOrder = order
		corner(item, 22)
		label(item, tab.text, SANS, CREAM, UDim2.new(1, -24, 0, 14), UDim2.fromOffset(12, 15))
		springy(item, function()
			if ShopGui.onTab then
				ShopGui.onTab(tab.key)
			end
		end)
		tabButtons[tab.key] = item
	end
end

function ShopGui.selectTab(key: string)
	for tabKey, item in tabButtons do
		local chosen = tabKey == key
		TweenService:Create(item, QUICK, { BackgroundColor3 = if chosen then GOLD else WINE }):Play()
		local text = item:FindFirstChildOfClass("TextLabel")
		if text then
			text.TextColor3 = if chosen then WINE else CREAM
		end
	end
end

function ShopGui.setCards(cards: { Card })
	for _, old in cardButtons do
		old:Destroy()
	end
	table.clear(cardButtons)
	for order, card in ipairs(cards) do
		local item = button(cardRow, UDim2.fromOffset(132, 118), UDim2.new(), WINE)
		item.Name = "Card_" .. card.id
		item.LayoutOrder = order
		corner(item, 12)
		local edge = stroke(item, GOLD, 2)
		edge.Name = "Edge"
		edge.Transparency = 1
		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.fromOffset(44, 44)
		swatch.Position = UDim2.new(0.5, -22, 0, 12)
		swatch.BackgroundColor3 = card.swatch
		swatch.Parent = item
		corner(swatch, 22)
		stroke(swatch, CREAM, 2).Transparency = 0.5
		label(item, card.title, SERIF, CREAM, UDim2.new(1, -12, 0, 18), UDim2.fromOffset(6, 64))
		local tag = label(item, card.tag, SANS, card.tagColor, UDim2.new(1, -12, 0, 13), UDim2.fromOffset(6, 90))
		tag.Name = "Tag"
		springy(item, function()
			if ShopGui.onCard then
				ShopGui.onCard(card.id)
			end
		end)
		cardButtons[card.id] = item
	end
	cardRow.CanvasPosition = Vector2.zero
end

function ShopGui.selectCard(id: string?)
	for cardId, item in cardButtons do
		local edge = item:FindFirstChild("Edge")
		if edge and edge:IsA("UIStroke") then
			TweenService:Create(edge, QUICK, { Transparency = if cardId == id then 0 else 1 }):Play()
		end
	end
end

-- The name of what you are looking at, a line under it, and what the button will do
-- (an empty action hides the button).
function ShopGui.setFocus(name: string, detail: string, actionLabel: string, strong: boolean)
	title.Text = name
	subtitle.Text = detail
	action.Visible = actionLabel ~= ""
	actionText.Text = actionLabel
	action.BackgroundColor3 = if strong then GOLD else WINE
	actionText.TextColor3 = if strong then WINE else CREAM
end

return ShopGui
