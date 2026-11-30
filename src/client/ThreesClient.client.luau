--!nonstrict
--[[
	ThreesClient (greybox): draws the table as a flat screen and sends the
	player's choices to the server. It never decides anything about the game;
	it only shows the view the server sends and explains what is legal.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local folder = ReplicatedStorage:WaitForChild("Threes")
local Rules = require(folder:WaitForChild("ThreesRules"))
local remotes = folder:WaitForChild("Remotes")
local Action = remotes:WaitForChild("Action")
local State = remotes:WaitForChild("State")
local Rejected = remotes:WaitForChild("Rejected")
local TableView = require(folder:WaitForChild("TableView"))

local CONFIG = Rules.DEFAULT_CONFIG
local SUIT_SYMBOL = { "♠", "♥", "♦", "♣" }
local SUIT_COLOR = {
	Color3.fromRGB(35, 35, 45),
	Color3.fromRGB(200, 45, 60),
	Color3.fromRGB(200, 45, 60),
	Color3.fromRGB(35, 35, 45),
}
local COLOR = {
	table = Color3.fromRGB(34, 92, 74),
	panel = Color3.fromRGB(30, 26, 26),
	face = Color3.fromRGB(250, 245, 232),
	dim = Color3.fromRGB(150, 150, 150),
	back = Color3.fromRGB(64, 96, 170),
	gold = Color3.fromRGB(222, 180, 90),
	teal = Color3.fromRGB(58, 150, 150),
	orange = Color3.fromRGB(214, 110, 44),
	white = Color3.fromRGB(255, 255, 255),
	ink = Color3.fromRGB(30, 30, 40),
}
local SPECIAL = {
	[CONFIG.resetRank] = { tag = "ANY", color = COLOR.teal },
	[CONFIG.lowRank] = { tag = "LOWER", color = COLOR.teal },
	[CONFIG.burnRank] = { tag = "CLEAR", color = COLOR.orange },
}

local view, names = nil, {}
local selected = {}
local lastMessage = ""

----------------------------------------------------------------------
-- building blocks
----------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "ThreesUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function make(className, props, parent)
	local instance = Instance.new(className)
	for key, value in pairs(props) do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function label(props, parent)
	local base = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextColor3 = COLOR.white,
		TextScaled = true,
		Text = "",
	}
	for key, value in pairs(props) do
		if key ~= "MaxTextSize" then
			base[key] = value
		end
	end
	local instance = make("TextLabel", base, parent)
	make("UITextSizeConstraint", { MaxTextSize = props.MaxTextSize or 28, MinTextSize = 8 }, instance)
	return instance
end

local function row(props, parent, padding)
	local frame = make("Frame", props, parent)
	frame.BackgroundTransparency = props.BackgroundTransparency or 1
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(padding or 0.01, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, frame)
	return frame
end

local function clear(container)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- card = { rank, suit } for a face, nil for a card back
-- style: "normal" | "legal" | "selected" | "dim"
local function makeCard(card, parent, order, style, caption)
	local button = make("TextButton", {
		AutoButtonColor = false,
		Text = "",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = card and COLOR.face or COLOR.back,
		LayoutOrder = order or 0,
	}, parent)
	make("UIAspectRatioConstraint", {
		AspectRatio = 0.7,
		AspectType = Enum.AspectType.ScaleWithParentSize,
		DominantAxis = Enum.DominantAxis.Height,
	}, button)
	make("UICorner", { CornerRadius = UDim.new(0.1, 0) }, button)
	local stroke = make("UIStroke", {
		Thickness = 2,
		Color = COLOR.ink,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, button)

	if card then
		local special = SPECIAL[card.rank]
		label({
			Text = Rules.RANK_NAMES[card.rank],
			TextColor3 = SUIT_COLOR[card.suit],
			Size = UDim2.fromScale(0.9, 0.45),
			Position = UDim2.fromScale(0.05, 0.03),
			MaxTextSize = 60,
		}, button)
		label({
			Text = SUIT_SYMBOL[card.suit],
			TextColor3 = SUIT_COLOR[card.suit],
			Size = UDim2.fromScale(0.9, 0.3),
			Position = UDim2.fromScale(0.05, 0.45),
			MaxTextSize = 44,
		}, button)
		if special then
			local tag = label({
				Text = special.tag,
				BackgroundTransparency = 0,
				BackgroundColor3 = special.color,
				TextColor3 = COLOR.ink,
				Size = UDim2.fromScale(0.9, 0.2),
				Position = UDim2.fromScale(0.05, 0.77),
				MaxTextSize = 18,
			}, button)
			make("UICorner", { CornerRadius = UDim.new(0.3, 0) }, tag)
			stroke.Color = special.color
			stroke.Thickness = 3
		end
	end
	if caption then
		label({
			Text = caption,
			Size = UDim2.fromScale(0.9, 0.3),
			Position = UDim2.fromScale(0.05, 0.35),
			MaxTextSize = 30,
		}, button)
	end

	if style == "legal" then
		stroke.Color = COLOR.gold
		stroke.Thickness = 4
	elseif style == "selected" then
		stroke.Color = COLOR.gold
		stroke.Thickness = 7
		button.BackgroundColor3 = Color3.fromRGB(255, 240, 170)
	elseif style == "dim" then
		button.BackgroundColor3 = COLOR.dim
	end
	return button
end

----------------------------------------------------------------------
-- static layout
----------------------------------------------------------------------

local root = make(
	"Frame",
	{ Size = UDim2.fromScale(1, 1), BackgroundColor3 = COLOR.table, BackgroundTransparency = 1, BorderSizePixel = 0 },
	gui
)
local opponents = row({ Position = UDim2.fromScale(0.02, 0.03), Size = UDim2.fromScale(0.96, 0.25) }, root, 0.02)
opponents.Visible = false
local center = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, root)
-- a soft shade along the bottom so the caption reads over pale cards
local captionShade = Instance.new("Frame")
captionShade.Name = "CaptionShade"
captionShade.AnchorPoint = Vector2.new(0.5, 1)
captionShade.Position = UDim2.fromScale(0.5, 1)
captionShade.Size = UDim2.fromScale(1, 0.26)
captionShade.BackgroundColor3 = Color3.new(0, 0, 0)
captionShade.BorderSizePixel = 0
captionShade.ZIndex = 0
captionShade.Parent = root
local shadeGradient = Instance.new("UIGradient")
shadeGradient.Rotation = 90
shadeGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.55, 0.5),
	NumberSequenceKeypoint.new(1, 0.25),
})
shadeGradient.Parent = captionShade
local status = label({
	Position = UDim2.fromScale(0.25, 0.865),
	Size = UDim2.fromScale(0.5, 0.06),
	MaxTextSize = 30,
	TextStrokeTransparency = 0.2,
}, root)
local hint = label({
	Position = UDim2.fromScale(0.25, 0.925),
	Size = UDim2.fromScale(0.5, 0.034),
	MaxTextSize = 16,
	Font = Enum.Font.Gotham,
	TextTransparency = 0.2,
	TextStrokeTransparency = 0.5,
}, root)
-- First-game lessons: one short line, shown once each, the first time a rule
-- actually happens at the table.
local lesson = label({
	Position = UDim2.fromScale(0.2, 0.815),
	Size = UDim2.fromScale(0.6, 0.036),
	MaxTextSize = 18,
	Font = Enum.Font.GothamMedium,
	TextColor3 = COLOR.gold,
	TextTransparency = 1,
	TextStrokeTransparency = 1,
}, root)
local taught = {}
local lessonToken = 0
local function teach(key, text)
	if taught[key] then
		return
	end
	taught[key] = true
	lessonToken += 1
	local token = lessonToken
	lesson.Text = text
	TweenService:Create(lesson, TweenInfo.new(0.25), { TextTransparency = 0, TextStrokeTransparency = 0.5 }):Play()
	task.delay(4.2, function()
		if lessonToken == token then
			TweenService:Create(lesson, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end
local myTable = row({ Position = UDim2.fromScale(0.3, 0.5), Size = UDim2.fromScale(0.4, 0.16) }, root, 0.012)
local actionButton = make("TextButton", {
	Position = UDim2.fromScale(0.74, 0.64),
	Size = UDim2.fromScale(0.24, 0.12),
	BackgroundColor3 = COLOR.gold,
	TextColor3 = COLOR.ink,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "",
	AutoButtonColor = true,
}, root)
make("UICorner", { CornerRadius = UDim.new(0.25, 0) }, actionButton)
make("UITextSizeConstraint", { MaxTextSize = 32, MinTextSize = 10 }, actionButton)
make("UIPadding", {
	PaddingLeft = UDim.new(0.05, 0),
	PaddingRight = UDim.new(0.05, 0),
	PaddingTop = UDim.new(0.15, 0),
	PaddingBottom = UDim.new(0.15, 0),
}, actionButton)

-- Optional move: you may pick up the pile even when you could play.
local pickupButton = make("TextButton", {
	Position = UDim2.fromScale(0.02, 0.595),
	Size = UDim2.fromScale(0.14, 0.085),
	BackgroundColor3 = COLOR.panel,
	TextColor3 = COLOR.white,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "Pick up pile",
	Visible = false,
}, root)
make("UICorner", { CornerRadius = UDim.new(0.25, 0) }, pickupButton)
make("UIStroke", { Thickness = 2, Color = COLOR.white, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pickupButton)
make("UITextSizeConstraint", { MaxTextSize = 20, MinTextSize = 8 }, pickupButton)
make("UIPadding", {
	PaddingLeft = UDim.new(0.08, 0),
	PaddingRight = UDim.new(0.08, 0),
	PaddingTop = UDim.new(0.15, 0),
	PaddingBottom = UDim.new(0.15, 0),
}, pickupButton)
local pickupArmed = false

local hand = make("ScrollingFrame", {
	Position = UDim2.fromScale(0.02, 0.785),
	Size = UDim2.fromScale(0.96, 0.2),
	BackgroundColor3 = COLOR.panel,
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollingDirection = Enum.ScrollingDirection.X,
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	CanvasSize = UDim2.fromScale(0, 0),
	ScrollBarThickness = 6,
}, root)
make("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0, 8),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, hand)
make("UIPadding", { PaddingTop = UDim.new(0.06, 0), PaddingBottom = UDim.new(0.1, 0) }, hand)

local bubble = label({
	Position = UDim2.fromScale(0.2, 0.47),
	Size = UDim2.fromScale(0.6, 0.08),
	BackgroundTransparency = 0,
	BackgroundColor3 = COLOR.ink,
	Visible = false,
	ZIndex = 10,
	MaxTextSize = 26,
}, root)
make("UICorner", { CornerRadius = UDim.new(0.3, 0) }, bubble)

local bubbleToken = 0
local function say(text)
	if TableView.wordless then
		return
	end
	bubbleToken += 1
	local token = bubbleToken
	bubble.Text = text
	bubble.Visible = true
	task.delay(3, function()
		if bubbleToken == token then
			bubble.Visible = false
		end
	end)
end

local function shake(button)
	local tween = TweenService:Create(
		button,
		TweenInfo.new(0.06, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true),
		{ Rotation = 8 }
	)
	tween:Play()
end

----------------------------------------------------------------------
-- words
----------------------------------------------------------------------

local function rankWord(rank)
	return Rules.RANK_NAMES[rank]
end

local function pileNeeds()
	if view.openingRank then
		return "Start with a " .. rankWord(view.openingRank)
	end
	local top = view.pileTop[#view.pileTop]
	if not top or top.rank == CONFIG.resetRank then
		return "Play anything"
	elseif top.rank == CONFIG.lowRank then
		return rankWord(CONFIG.lowRank) .. " or lower"
	end
	return rankWord(top.rank) .. " or higher"
end

local function whyNot(rank)
	if view.openingRank then
		return "The first card must be a " .. rankWord(view.openingRank) .. "."
	end
	local top = view.pileTop[#view.pileTop]
	if top and top.rank == CONFIG.lowRank then
		return "Too high! After a 7 you need a 7 or lower."
	end
	return "Too low! You need a " .. rankWord(top.rank) .. " or higher."
end

local REJECT_TEXT = {
	NotYourTurn = "Wait for your turn.",
	TooLow = "That card is too low.",
	SevenNeedsLower = "After a 7 you need a 7 or lower.",
	MustOpenWithLowest = "Start with your lowest card.",
	MustMatchRank = "Cards played together must match.",
	YouCanPlay = "You have a card you can play.",
	PlayYourHandFirst = "Play the cards in your hand first.",
}

local function describe(events)
	local parts = {}
	for _, event in ipairs(events) do
		local who = names[event.player] or "?"
		if event.player == view.you then
			who = "You"
		end
		if event.type == "play" then
			local ranks = {}
			for _, card in ipairs(event.cards) do
				table.insert(ranks, rankWord(card.rank))
			end
			table.insert(parts, who .. " played " .. table.concat(ranks, " + ") .. ".")
		elseif event.type == "burn" then
			table.insert(parts, "Pile cleared! Go again.")
		elseif event.type == "pickup" then
			table.insert(parts, who .. " picked up " .. #event.cards .. " cards.")
		elseif event.type == "flipFail" then
			table.insert(parts, who .. " flipped a " .. rankWord(event.card.rank) .. ". Too bad!")
		elseif event.type == "takeUps" then
			table.insert(parts, who .. " picked up the face-up cards.")
		end
	end
	return table.concat(parts, " ")
end

----------------------------------------------------------------------
-- drawing the view
----------------------------------------------------------------------

----------------------------------------------------------------------
-- big moments: flying cards, banners, flashes, reactions
----------------------------------------------------------------------

local anchors = { players = {}, pile = nil }
local lastMove = {}

local fx = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 20 }, root)
local bubbles = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 22 }, root)
local flash = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = COLOR.white,
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 25,
}, root)
local banner = label({
	Position = UDim2.fromScale(0.5, 0.42),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromScale(0.9, 0.24),
	Visible = false,
	ZIndex = 30,
	MaxTextSize = 110,
	TextColor3 = COLOR.gold,
	TextStrokeTransparency = 0,
	TextStrokeColor3 = COLOR.ink,
	Font = Enum.Font.Bodoni,
}, root)
local bannerScale = make("UIScale", { Scale = 1 }, banner)

local function centerOf(guiObject)
	local position, size = guiObject.AbsolutePosition, guiObject.AbsoluteSize
	local origin = root.AbsolutePosition
	return Vector2.new(position.X + size.X / 2 - origin.X, position.Y + size.Y / 2 - origin.Y)
end

local function flyCard(card, fromGui, toGui, seconds)
	if not fromGui or not toGui then
		return nil
	end
	local height = root.AbsoluteSize.Y * 0.22
	local holder = make("Frame", {
		Size = UDim2.fromOffset(height * 0.7, height),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Rotation = math.random(-25, 25),
	}, fx)
	local from, to = centerOf(fromGui), centerOf(toGui)
	holder.Position = UDim2.fromOffset(from.X, from.Y)
	makeCard(card, holder, 0, "normal")
	TweenService:Create(holder, TweenInfo.new(seconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(to.X, to.Y),
		Rotation = math.random(-6, 6),
	}):Play()
	return holder
end

local function bigText(text, color, seconds)
	if TableView.wordless then
		task.wait(math.min(seconds, 0.3)) -- keep the beat the banner used to hold
		return
	end
	banner.Text = text
	banner.TextColor3 = color
	banner.Rotation = 0
	bannerScale.Scale = 0.2
	banner.Visible = true
	TweenService
		:Create(bannerScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	task.wait(seconds)
	banner.Visible = false
end

local function flashScreen(color)
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = 0.15
	TweenService:Create(flash, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
end

local function shakeScreen(strength)
	for _ = 1, 7 do
		root.Position = UDim2.fromOffset(math.random(-strength, strength), math.random(-strength, strength))
		task.wait(0.03)
	end
	root.Position = UDim2.fromOffset(0, 0)
end

-- A speech bubble over a player's panel ("Boom!", "Nooo!").
local function react(p, text)
	local target = anchors.players[p]
	if not target or not view or p == view.you then
		return
	end
	local at = centerOf(target)
	local bubbleLabel = label({
		Text = text,
		BackgroundTransparency = 0,
		BackgroundColor3 = COLOR.white,
		TextColor3 = COLOR.ink,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(at.X, at.Y + target.AbsoluteSize.Y * 0.45),
		Size = UDim2.fromScale(0.16, 0.07),
		MaxTextSize = 30,
		Font = Enum.Font.FredokaOne,
		Rotation = math.random(-6, 6),
	}, bubbles)
	make("UICorner", { CornerRadius = UDim.new(0.4, 0) }, bubbleLabel)
	task.delay(1.8, function()
		bubbleLabel:Destroy()
	end)
end

local function pick(list)
	return list[math.random(1, #list)]
end

-- Throw every card on the pile off the table.
local function scatterPile()
	local size = root.AbsoluteSize
	local function throw(guiObject)
		local angle = math.random() * math.pi * 2
		local distance = size.X * 0.7
		local position = guiObject.Position
		TweenService:Create(guiObject, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = position + UDim2.fromOffset(math.cos(angle) * distance, math.sin(angle) * distance),
			Rotation = math.random(-540, 540),
		}):Play()
	end
	if anchors.pile then
		for _, child in ipairs(anchors.pile:GetChildren()) do
			if child:IsA("GuiObject") then
				throw(child)
			end
		end
	end
	for _, child in ipairs(fx:GetChildren()) do
		throw(child)
	end
end

local function nameOf(p)
	if view and p == view.you then
		return "You"
	end
	return names[p] or "?"
end

-- Plays the story of one move before the screen updates to the new state.
local function playEvents(events)
	for _, event in ipairs(events) do
		local who = event.player
		if event.type == "play" then
			local ranks = {}
			for _, card in ipairs(event.cards) do
				table.insert(ranks, Rules.RANK_NAMES[card.rank])
			end
			lastMove[who] = "Played " .. ranks[1] .. (#ranks > 1 and (" x" .. #ranks) or "")
			TableView.play(event)
			local rank = event.cards[1].rank
			if event.from == "down" then
				TableView.react(who, pick({ "Lucky.", "That will do." }), "happy")
			end
			if rank == CONFIG.burnRank then
				teach("ten", "a 10 clears the pile and that player goes again")
			elseif rank == CONFIG.resetRank then
				teach("two", "a 2 goes on anything")
			elseif rank == CONFIG.lowRank then
				teach("seven", "after a 7 the next card must be 7 or lower")
			elseif #event.cards >= 2 then
				teach("multi", "same number? tap the stack again to pull out another")
			end
			if #event.cards >= 2 and rank ~= CONFIG.burnRank then
				bigText(#event.cards .. "x", COLOR.gold, 0.55)
			elseif rank == CONFIG.resetRank then
				bigText("RESET", COLOR.gold, 0.5)
			elseif rank == CONFIG.lowRank then
				bigText("SEVEN OR LOWER", COLOR.gold, 0.55)
			end
		elseif event.type == "burn" then
			if event.reason == "ten" then
				TableView.react(who, pick({ "Cleared.", "Start again." }), "happy")
				task.spawn(bigText, "PILE CLEARED", COLOR.gold, 1.1)
			else
				teach("four", "four of a kind clears the pile too")
				TableView.react(who, pick({ "Four of a kind.", "All four." }), "happy")
				task.spawn(bigText, "FOUR OF A KIND", COLOR.gold, 1.2)
			end
			TableView.play(event)
			lastMove[who] = "Cleared the pile!"
			task.wait(1.1)
		elseif event.type == "flipFail" then
			TableView.play(event)
			teach("flip", "face-down cards are a gamble: too low and you take the pile")
			TableView.react(who, pick({ "Unlucky.", "Ouch." }), "sad")
			bigText("FLIPPED A " .. Rules.RANK_NAMES[event.card.rank], COLOR.white, 0.8)
		elseif event.type == "pickup" then
			local count = #event.cards
			teach("pickup", "nothing to play means taking the whole pile")
			lastMove[who] = "Picked up " .. count .. (count == 1 and " card" or " cards")
			TableView.react(who, pick({ "That hurts.", "Not again.", "Heavy hand." }), "sad")
			TableView.play(event)
			if count >= 6 then
				TableView.shake(0.4, 0.3)
				bigText(string.upper(nameOf(who)) .. " PICKS UP " .. count, COLOR.white, 0.9)
			end
		elseif event.type == "takeUps" then
			teach("ups", "hand and deck empty: the saved cards come next, then the face-down ones")
			lastMove[who] = "Took the face-up cards"
			TableView.play(event)
		elseif event.type == "draw" then
			TableView.play(event)
		elseif event.type == "win" then
			TableView.play(event)
			bigText(who == view.you and "YOU WIN" or (string.upper(nameOf(who)) .. " WINS"), COLOR.gold, 1.8)
		end
	end
end

----------------------------------------------------------------------
-- the whole pile, on request
----------------------------------------------------------------------

local pileOverlay = make("TextButton", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = COLOR.ink,
	BackgroundTransparency = 0.1,
	Text = "",
	AutoButtonColor = false,
	Visible = false,
	ZIndex = 40,
}, root)
label({
	Text = "Every card in the pile, oldest first. Tap anywhere to close.",
	Position = UDim2.fromScale(0.05, 0.03),
	Size = UDim2.fromScale(0.9, 0.08),
	MaxTextSize = 30,
}, pileOverlay)
local pileGrid = make("Frame", {
	Position = UDim2.fromScale(0.04, 0.13),
	Size = UDim2.fromScale(0.92, 0.84),
	BackgroundTransparency = 1,
}, pileOverlay)
make("UIGridLayout", {
	CellSize = UDim2.fromScale(0.065, 0.23),
	CellPadding = UDim2.fromScale(0.012, 0.02),
	SortOrder = Enum.SortOrder.LayoutOrder,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
}, pileGrid)
pileOverlay.Activated:Connect(function()
	pileOverlay.Visible = false
end)

local function showWholePile()
	clear(pileGrid)
	for i, card in ipairs(view.pile or view.pileTop) do
		local cardButton = makeCard(card, pileGrid, i, "normal")
		cardButton.Active = false
		cardButton.Interactable = false
	end
	pileOverlay.Visible = true
end

local function countSelected()
	local ids = {}
	for id in pairs(selected) do
		table.insert(ids, id)
	end
	table.sort(ids)
	return #ids, ids
end

local render

local function isLegal(rank)
	return view.legalRanks ~= nil and table.find(view.legalRanks, rank) ~= nil
end

local setupToken = 0

local function onHandCard(card, button)
	local me = view.players[view.you]
	if view.phase == "setup" then
		if me.upsChosen then
			return
		end
		if selected[card.id] then
			selected[card.id] = nil
		elseif countSelected() < CONFIG.upCount then
			selected[card.id] = true
		else
			say("Only three! Tap one to put it back.")
			TableView.shakeCard(card.id)
		end
		render()
		setupToken += 1
		local token = setupToken
		if countSelected() == CONFIG.upCount then
			task.delay(1.6, function()
				if setupToken == token and view and view.phase == "setup" and countSelected() == CONFIG.upCount then
					local _, ids = countSelected()
					Action:FireServer("chooseUps", ids)
				end
			end)
		end
	end
end

local function renderCenter()
	clear(center)
end

local function renderMine()
	local me = view.players[view.you]
	local myTurn = view.phase == "play" and view.turn == view.you
	-- Your cards are held in 3D in front of you; nothing is drawn on the screen.
	clear(myTable)
	clear(hand)
	myTable.Visible = false
	hand.Visible = false

	local cards = table.clone(me.hand or {})
	table.sort(cards, function(a, b)
		local sa, sb = Rules.strength(CONFIG, a.rank), Rules.strength(CONFIG, b.rank)
		if sa ~= sb then
			return sa < sb
		end
		return a.id < b.id
	end)
	local styles = {}
	for _, card in ipairs(cards) do
		if selected[card.id] then
			styles[card.id] = "selected"
		elseif myTurn then
			styles[card.id] = isLegal(card.rank) and "legal" or "dim"
		else
			styles[card.id] = "normal"
		end
	end
	TableView.setHand(cards, styles, view.phase)
end

local renderAction_onClick = nil

local function renderAction()
	local me = view.players[view.you]
	local n, ids = countSelected()
	local text, enabled, onClick = "", false, nil
	if view.phase == "setup" then
		if me.upsChosen then
			text = "Waiting for the others..."
			status.Text = "Your face-up cards are locked in."
		else
			text = ("Lock in my face-up cards (%d/3)"):format(n)
			enabled = n == CONFIG.upCount
			status.Text = "Pick your 3 best cards to save for later. Tip: keep 2s and 10s!"
			onClick = function()
				Action:FireServer("chooseUps", ids)
			end
		end
	elseif view.phase == "play" then
		if view.turn ~= view.you then
			text = (names[view.turn] or "?") .. " is playing..."
			status.Text = text
		elseif view.mustFlip then
			text = "Pick a face-down card"
			status.Text = "Your turn! Pick a face-down card. No peeking!"
		elseif view.canPickUp and #view.legalRanks == 0 then
			text = "Pick up the pile"
			enabled = true
			status.Text = "Your turn! No card works, so pick up the pile."
			onClick = function()
				Action:FireServer("pickup")
			end
		elseif n > 0 then
			text = n == 1 and "Play this card" or ("Play these %d cards"):format(n)
			enabled = true
			status.Text = "Your turn! Tap Play, or add matching cards first."
			onClick = function()
				Action:FireServer("play", ids)
			end
		else
			text = "Choose a card"
			status.Text = "Your turn! " .. pileNeeds() .. "."
		end
	else
		local won = view.winner == view.you
		status.Text = won and "You win! Great game!" or ((names[view.winner] or "?") .. " wins. Good game!")
		text = "Play again"
		enabled = true
		onClick = function()
			Action:FireServer("newGame")
		end
	end
	actionButton.Text = text
	actionButton.Active = enabled
	actionButton.AutoButtonColor = enabled
	actionButton.BackgroundColor3 = enabled and COLOR.gold or COLOR.panel
	actionButton.TextColor3 = enabled and COLOR.ink or COLOR.white
	actionButton:SetAttribute("Enabled", enabled)
	pickupArmed = false
	pickupButton.Text = "Pick up pile"
	pickupButton.Visible = false
	renderAction_onClick = onClick
end

actionButton.Activated:Connect(function()
	if actionButton:GetAttribute("Enabled") and renderAction_onClick then
		local callback = renderAction_onClick
		renderAction_onClick = nil
		callback()
	end
end)

pickupButton.Activated:Connect(function()
	if not pickupButton.Visible then
		return
	end
	if pickupArmed then
		pickupArmed = false
		Action:FireServer("pickup")
	else
		pickupArmed = true
		pickupButton.Text = "Sure? Tap again"
		say(("You have a card you can play. Picking up adds %d cards to your hand."):format(view.pileCount))
	end
end)

local playsMade = 0

-- The only words in a game: whose move it is, and one tip while you are new.
local function renderCaption()
	local me = view.players[view.you]
	local text, tip = "", ""
	if view.phase == "setup" then
		if me.upsChosen then
			text = "WAIT"
		else
			text = "PICK 3 TO SAVE"
			tip = "tap a card to move it up"
		end
	elseif view.phase == "play" then
		if view.turn ~= view.you then
			text = "WAIT"
		elseif view.mustFlip then
			text = "YOUR TURN"
			tip = "tap a face-down card"
		elseif #view.legalRanks == 0 then
			text = "TAKE THE PILE"
			tip = "double tap the pile"
		else
			text = "YOUR TURN"
			-- a new player gets the control first, then what the pile needs;
			-- the 7 rule is always spelled out because it runs backwards
			local top = view.pileTop[#view.pileTop]
			if playsMade < 2 then
				tip = "tap a card to pull it out, tap it again to play"
			elseif top and top.rank == CONFIG.lowRank then
				tip = "play a 7 or lower"
			elseif playsMade < 8 then
				tip = string.lower(pileNeeds())
			end
		end
	else
		text = view.winner == view.you and "YOU WIN" or (string.upper(names[view.winner] or "") .. " WINS")
		tip = "tap the deck to play again"
	end
	status.Text = text
	hint.Text = tip
end

render = function()
	if not view then
		return
	end
	clear(fx)
	anchors.players[view.you] = hand
	renderCenter()
	renderMine()
	renderAction()
	renderCaption()
end

-- States are shown one at a time so every move gets its moment.
TableView.onDeckTapped = function()
	if not view then
		status.Text = "DEALING"
		hint.Text = ""
		Action:FireServer("ready") -- seated, no game yet: deal me in
	elseif view.phase == "over" then
		Action:FireServer("newGame")
		task.delay(0.4, function()
			Action:FireServer("ready")
		end)
	end
end

local pileTapToken = 0
local pileTapPending = false
TableView.onPileTapped = function()
	if not view or view.phase ~= "play" then
		return
	end
	pileTapToken += 1
	local token = pileTapToken
	if pileTapPending then
		-- second quick tap: take the pile (if it is yours to take)
		pileTapPending = false
		if view.turn == view.you and view.canPickUp then
			Action:FireServer("pickup")
		end
		return
	end
	pileTapPending = true
	task.delay(0.45, function()
		if pileTapPending and pileTapToken == token then
			pileTapPending = false
			TableView.spreadPile() -- a single tap: fan it out to look through it
		end
	end)
end

local function handCard(cardId)
	if not view then
		return nil
	end
	for _, card in ipairs(view.players[view.you].hand or {}) do
		if card.id == cardId then
			return card
		end
	end
	return nil
end

-- Plays every pulled-out card. They all share one number: pulling a card of another
-- number puts the others back.
local function playPulled()
	local ids = {}
	local rank = nil
	for _, card in ipairs(view.players[view.you].hand or {}) do
		if selected[card.id] then
			table.insert(ids, card.id)
			rank = card.rank
		end
	end
	if #ids == 0 then
		return
	end
	local myTurn = view.phase == "play" and view.turn == view.you
	if not (myTurn and isLegal(rank)) then
		for _, id in ipairs(ids) do
			TableView.shakeCard(id)
		end
		return
	end
	playsMade += 1
	selected = {}
	TableView.anticipate(ids)
	Action:FireServer("play", ids)
end

-- Pulls one card out of its stack, ready to play. Cards of a different number go back.
local function pull(card)
	for _, other in ipairs(view.players[view.you].hand or {}) do
		if selected[other.id] and other.rank ~= card.rank then
			selected[other.id] = nil
		end
	end
	selected[card.id] = true
	render()
end

-- No timing anywhere: tap a stack to pull a card out, tap the pulled-out card (or the
-- stack once it has nothing left to pull) to play.
TableView.onCardTapped = function(cardId, where)
	local card = handCard(cardId)
	if not card then
		return
	end
	if view.phase == "setup" then
		onHandCard(card)
	elseif view.phase == "play" then
		if where == "hand" then
			pull(card)
		else
			playPulled()
		end
	end
end

-- A tap on bare felt puts pulled-out cards back.
TableView.onMissTapped = function()
	if view and view.phase == "play" and next(selected) then
		selected = {}
		render()
	end
end

TableView.onDownTapped = function(slot)
	if not view or view.phase ~= "play" then
		return
	end
	if view.turn ~= view.you then
		say("These stay face-down until the end.")
	elseif view.mustFlip then
		Action:FireServer("flip", slot)
	else
		say("Play the cards in your hand first.")
	end
end

-- Nothing is shown until you sit down at a table.
root.Visible = false
actionButton.Visible = false

local leaveButton = make("TextButton", {
	Text = "X",
	Position = UDim2.fromScale(0.012, 0.925),
	Size = UDim2.fromScale(0.035, 0.06),
	BackgroundColor3 = COLOR.panel,
	TextColor3 = COLOR.white,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
}, root)
make("UICorner", { CornerRadius = UDim.new(0.4, 0) }, leaveButton)
make("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 8 }, leaveButton)
make(
	"UIPadding",
	{
		PaddingTop = UDim.new(0.2, 0),
		PaddingBottom = UDim.new(0.2, 0),
		PaddingLeft = UDim.new(0.06, 0),
		PaddingRight = UDim.new(0.06, 0),
	},
	leaveButton
)
leaveButton.Activated:Connect(function()
	Action:FireServer("leave")
end)

-- Seated, but the game has not started: show who is here and a Ready button.
local function showWaiting(meta)
	view = nil
	selected = {}
	lastMove = {}
	lastMessage = ""
	clear(center)
	clear(hand)
	clear(myTable)
	clear(fx)
	myTable.Visible = false
	pickupButton.Visible = false

	local mine = meta.seats[meta.seat]
	local others = 0
	for p, seat in ipairs(meta.seats) do
		if p ~= meta.seat and not seat.empty then
			others += 1
		end
	end
	local enabled = not mine.ready
	if mine.ready then
		status.Text = "WAITING"
		hint.Text = "the others are getting ready"
		actionButton.Text = "Waiting..."
		renderAction_onClick = nil
	else
		status.Text = "TAP THE DECK TO DEAL"
		hint.Text = others > 0 and "the game starts when everyone has tapped" or "empty seats are filled by the house"
		actionButton.Text = "Ready!"
		renderAction_onClick = function()
			Action:FireServer("ready")
		end
	end
	actionButton.Active = enabled
	actionButton.AutoButtonColor = enabled
	actionButton.BackgroundColor3 = enabled and COLOR.gold or COLOR.panel
	actionButton.TextColor3 = enabled and COLOR.ink or COLOR.white
	actionButton:SetAttribute("Enabled", enabled)
	TableView.showWaiting(meta.seats)
end

-- States are shown one at a time so every move gets its moment.
local queue = {}
local busy = false

local function processQueue()
	if busy then
		return
	end
	busy = true
	while #queue > 0 do
		local item = table.remove(queue, 1)
		local meta = item.meta
		if not meta or meta.left then
			TableView.leave()
			view = nil
			root.Visible = false
			banner.Visible = false
			pileOverlay.Visible = false
		else
			local model = workspace:WaitForChild(meta.tableName, 5)
			if model then
				if not TableView.isAt(model, meta.seat) then
					TableView.enter(model, meta.seat)
					view = nil
				end
				root.Visible = true
				names = item.names or names
				if not item.view then
					showWaiting(meta)
				else
					if view and #item.events > 0 then
						local ok, err = pcall(playEvents, item.events)
						if not ok then
							warn("Threes: animation problem: " .. tostring(err))
							banner.Visible = false
						end
					end
					if item.view.phase == "setup" and (not view or view.phase ~= "setup") then
						TableView.deal(item.view)
					end
					view = item.view
					selected = {}
					if view.phase == "setup" then
						lastMove = {}
						lastMessage = ""
					end
					local text = describe(item.events)
					if text ~= "" then
						lastMessage = text
					end
					render()
					TableView.sync(view, names, lastMove)
				end
			end
		end
	end
	busy = false
end

State.OnClientEvent:Connect(function(newView, events, newNames, meta)
	table.insert(queue, { view = newView, events = events or {}, names = newNames, meta = meta })
	task.spawn(processQueue)
end)

Rejected.OnClientEvent:Connect(function(reason)
	say(REJECT_TEXT[reason] or "You can't do that right now.")
	render()
end)

Action:FireServer("sync")
