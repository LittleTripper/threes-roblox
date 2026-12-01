--!strict
--[[
	CardFactory — makes the card objects.

	A card is one rounded mesh with a painted face on top and a painted back
	underneath. An unknown card (anything the server has not told this player)
	is made blank on the face side, so nothing hidden can be read out of it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Layout = require(shared:WaitForChild("TableLayout"))
local Rules = require(shared:WaitForChild("ThreesRules"))
local Types = require(shared:WaitForChild("Types"))

type Card = Types.Card

local CARD_BLANK = shared:WaitForChild("CardBlank") :: BasePart
local CONFIG = Rules.DEFAULT_CONFIG

local RED = Color3.fromRGB(205, 45, 60)
local BLACK = Color3.fromRGB(35, 35, 45)
local SUIT_COLOR = { BLACK, RED, RED, BLACK }
local SUIT_SYMBOL = { "♠", "♥", "♦", "♣" }
local BACK_PANEL = Color3.fromRGB(112, 26, 36)
local BACK_GILT = Color3.fromRGB(196, 158, 80)
local BACK_MONOGRAM = Color3.fromRGB(214, 176, 96)
local HAIRLINE = Color3.fromRGB(212, 198, 168)

local RANK_FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local CORNER_STUDS = 0.16 -- matches the rounded card mesh
local FACE_PIXELS = 80 -- pixels per stud on a printed face
local BACK_PIXELS = 40
local PULSE = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

local CardFactory = {
	FACE = Color3.fromRGB(252, 247, 235),
	BACK = Color3.fromRGB(84, 18, 26),
	GOLD = Color3.fromRGB(214, 172, 84),
	TEAL = Color3.fromRGB(58, 150, 150),
	ORANGE = Color3.fromRGB(214, 110, 44),
	DIMMED = Color3.fromRGB(118, 116, 110),
}

export type Special = { tag: string, color: Color3 }

-- The three numbers with a rule of their own, and the word printed on them.
local SPECIAL: { [number]: Special } = {
	[CONFIG.resetRank] = { tag = "ANY", color = CardFactory.TEAL },
	[CONFIG.lowRank] = { tag = "LOWER", color = CardFactory.TEAL },
	[CONFIG.burnRank] = { tag = "CLEAR", color = CardFactory.ORANGE },
}

function CardFactory.special(rank: number): Special?
	return SPECIAL[rank]
end

local function text(
	parent: Instance,
	value: string,
	color: Color3,
	position: UDim2,
	size: UDim2,
	font: Font?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	if font then
		label.FontFace = font
	end
	label.TextScaled = true
	label.Text = value
	label.TextColor3 = color
	label.Position = position
	label.Size = size
	label.Parent = parent
	return label
end

local function rounded(target: GuiObject, pixels: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, pixels)
	corner.Parent = target
end

local function outline(target: GuiObject, color: Color3, thickness: number, onBorder: boolean): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	if onBorder then
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	stroke.Parent = target
	return stroke
end

-- A rounded sheet covering one side of a part. Returns the sheet and its frame (named "Face").
function CardFactory.sheet(part: BasePart, side: Enum.NormalId, color: Color3, pixels: number): (SurfaceGui, Frame)
	local gui = Instance.new("SurfaceGui")
	gui.Face = side
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixels
	gui.LightInfluence = 0.85
	gui.Parent = part
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Size = UDim2.fromScale(1, 1)
	face.BackgroundColor3 = color
	face.BorderSizePixel = 0
	face.Parent = gui
	rounded(face, math.floor(CORNER_STUDS * pixels + 0.5))
	return gui, face
end

local function printFace(face: Frame, card: Card)
	local ink = SUIT_COLOR[card.suit]
	local suit = SUIT_SYMBOL[card.suit]
	local name = Rules.RANK_NAMES[card.rank]
	local special = SPECIAL[card.rank]
	if special then
		outline(face, special.color, 6, true)
	end
	-- printed hairline border
	local line = Instance.new("Frame")
	line.BackgroundTransparency = 1
	line.Size = UDim2.fromScale(0.88, 0.915)
	line.Position = UDim2.fromScale(0.06, 0.0425)
	line.Parent = face
	rounded(line, 7)
	outline(line, HAIRLINE, 1.5, false)
	-- corner index, then one large number you can read from across the table
	text(face, name, ink, UDim2.fromScale(0.08, 0.055), UDim2.fromScale(0.3, 0.16), RANK_FONT)
	text(face, suit, ink, UDim2.fromScale(0.12, 0.21), UDim2.fromScale(0.22, 0.11))
	text(face, name, ink, UDim2.fromScale(0.1, 0.27), UDim2.fromScale(0.8, 0.4), RANK_FONT)
	if special then
		text(face, suit, ink, UDim2.fromScale(0.32, 0.655), UDim2.fromScale(0.36, 0.15))
		local tag = text(face, special.tag, BLACK, UDim2.fromScale(0.12, 0.815), UDim2.fromScale(0.76, 0.115))
		tag.BackgroundTransparency = 0
		tag.BackgroundColor3 = special.color
		rounded(tag, 6)
	else
		text(face, suit, ink, UDim2.fromScale(0.3, 0.66), UDim2.fromScale(0.4, 0.19))
		local mirrored = text(face, name, ink, UDim2.fromScale(0.62, 0.785), UDim2.fromScale(0.3, 0.16), RANK_FONT)
		mirrored.Rotation = 180
	end
end

-- Burgundy, a gold frame, and a diamond holding the game's 3.
local function printBack(back: Frame)
	local inner = Instance.new("Frame")
	inner.Size = UDim2.fromScale(0.82, 0.87)
	inner.Position = UDim2.fromScale(0.09, 0.065)
	inner.BackgroundColor3 = BACK_PANEL
	inner.BorderSizePixel = 0
	inner.Parent = back
	rounded(inner, 4)
	outline(inner, BACK_GILT, 2, false)
	local diamond = Instance.new("Frame")
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Position = UDim2.fromScale(0.5, 0.5)
	diamond.Size = UDim2.fromOffset(30, 30)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = CardFactory.BACK
	diamond.BorderSizePixel = 0
	diamond.Parent = back
	outline(diamond, BACK_GILT, 2, false)
	local monogram = text(back, "3", BACK_MONOGRAM, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(24, 24), RANK_FONT)
	monogram.AnchorPoint = Vector2.new(0.5, 0.5)
end

-- A new card, not yet parented. Pass nil for a card this player may not see.
-- Every printed side is a surface of its own to draw, and a table holds dozens of cards, so
-- a card only gets the sides someone will see: an unknown card has a back and nothing on
-- its hidden face; `faceOnly` leaves the back off a card that never turns over.
function CardFactory.new(card: Card?, faceOnly: boolean?): BasePart
	local part = CARD_BLANK:Clone()
	part.Name = if card then "Card" else "CardBack"
	part.Size = Layout.CARD_SIZE
	if card then
		local _, face = CardFactory.sheet(part, Enum.NormalId.Top, CardFactory.FACE, FACE_PIXELS)
		printFace(face, card)
	end
	if not (card and faceOnly) then
		local _, back = CardFactory.sheet(part, Enum.NormalId.Bottom, CardFactory.BACK, BACK_PIXELS)
		printBack(back)
	end
	return part
end

-- Changes a card's size while keeping its printing in proportion.
function CardFactory.resize(part: BasePart, scale: number, thickness: number)
	part.Size = Vector3.new(Layout.CARD_SIZE.X * scale, thickness, Layout.CARD_SIZE.Z * scale)
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("SurfaceGui") then
			child.PixelsPerStud /= scale
		end
	end
end

-- Changes a card from one size to another (1 is full size), printing and all. Unlike
-- resize it can be called again and again on the same card.
function CardFactory.rescale(part: BasePart, from: number, to: number, thickness: number)
	part.Size = Vector3.new(Layout.CARD_SIZE.X * to, thickness, Layout.CARD_SIZE.Z * to)
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("SurfaceGui") then
			child.PixelsPerStud *= from / to
		end
	end
end

-- The printed side of a card, for restyling it (dimming, outlining).
function CardFactory.faceOf(part: BasePart): Frame?
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("SurfaceGui") and child.Face == Enum.NormalId.Top then
			return child:FindFirstChild("Face") :: Frame?
		end
	end
	return nil
end

-- A breathing outline that says "this one". Cards glow along their own rounded edge.
function CardFactory.pulse(part: BasePart, color: Color3)
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("SurfaceGui") then
			local face = child:FindFirstChild("Face")
			if face and face:IsA("Frame") then
				local stroke = outline(face, color, child.PixelsPerStud * 0.09, true)
				stroke.Name = "Pulse"
				TweenService:Create(stroke, PULSE, { Transparency = 0.8 }):Play()
			end
		end
	end
	local glow = Instance.new("Highlight")
	glow.FillTransparency = 1
	glow.OutlineColor = color
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = part
	TweenService:Create(glow, PULSE, { OutlineTransparency = 0.85 }):Play()
end

return CardFactory
