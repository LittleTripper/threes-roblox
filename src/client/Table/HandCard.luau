--!strict
--[[
	HandCard — one card in your hand: the part, its shadow on the felt, its
	gold edge, and everything the hand tracks about it while it moves.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Layout = require(shared:WaitForChild("TableLayout"))
local Types = require(shared:WaitForChild("Types"))
local CardFactory = require(script.Parent.CardFactory)
local Scene = require(script.Parent.Scene)

type Card = Types.Card

local SELECTED_TINT = Color3.fromRGB(255, 240, 190)
local SHADOW_PIXELS = 20

export type Style = "normal" | "legal" | "selected" | "dim"

export type Entry = {
	card: Card,
	part: BasePart,
	face: Frame,
	edge: UIStroke,
	shadow: BasePart,
	shadowFace: Frame,
	style: Style,
	setup: boolean,
	index: number, -- place in display order; also its layer
	count: number,
	group: number, -- which stack
	groupCount: number,
	depth: number, -- place in the stack, 1 at the bottom
	offset: number, -- studs along the row from its middle (see Hand's layout)
	scale: number, -- how big it lies in the row: 1 is full size, less when the hand is crowded
	sized: number, -- the size it is drawn at now (a pulled-out card is always full size)
	slotIndex: number?, -- set while it sits in your saved row during setup
	stageIndex: number?, -- set while it is pulled out
	stageCount: number,
	rest: CFrame, -- where it belongs now
	stackRest: CFrame, -- its place in its stack, even while pulled out
	target: CFrame, -- rest plus hover, or the pile while thrown
	position: Vector3,
	velocity: Vector3,
	rotation: CFrame,
	holdUntil: number,
	shakeUntil: number,
	thrownUntil: number?,
}

local HandCard = {}

-- Shows a card in its current style: playable, pulled out, dimmed or plain.
function HandCard.restyle(entry: Entry)
	local style = entry.style
	local special = CardFactory.special(entry.card.rank)
	entry.face.BackgroundColor3 = if style == "dim"
		then CardFactory.DIMMED
		elseif style == "selected" then SELECTED_TINT
		else CardFactory.FACE
	if style == "legal" or style == "selected" then
		entry.edge.Enabled = true
		entry.edge.Color = CardFactory.GOLD
		entry.edge.Thickness = if style == "selected" then 11 else 7
	elseif special then
		entry.edge.Enabled = true
		entry.edge.Color = special.color
		entry.edge.Thickness = 6
	else
		entry.edge.Enabled = false
	end
end

-- A soft blob on the felt under a card. It spreads and fades as the card lifts,
-- which is most of what makes a lifted card look lifted.
local function newShadow(parent: BasePart): (BasePart, Frame)
	local shadow = Instance.new("Part")
	shadow.Name = "Shadow"
	shadow.Transparency = 1
	shadow.Anchored = true
	shadow.CanCollide = false
	shadow.CanTouch = false
	shadow.CanQuery = false
	shadow.CastShadow = false
	shadow.Size = Vector3.new(Layout.CARD_SIZE.X, 0.02, Layout.CARD_SIZE.Z)
	local gui, face = CardFactory.sheet(shadow, Enum.NormalId.Top, Color3.new(0, 0, 0), SHADOW_PIXELS)
	gui.LightInfluence = 0
	face.BackgroundTransparency = 0.6
	shadow.Parent = parent
	return shadow, face
end

local function newEdge(face: Frame): UIStroke
	local edge = Instance.new("UIStroke")
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Enabled = false
	edge.Parent = face
	return edge
end

-- Makes a card for the hand, starting at `start` and held there until `holdUntil`.
function HandCard.new(card: Card, start: CFrame, holdUntil: number): Entry
	local part = CardFactory.new(card, true) -- your own cards never show their backs
	part.Size = Vector3.new(Layout.CARD_SIZE.X, 0.02, Layout.CARD_SIZE.Z)
	part:SetAttribute("CardId", card.id)
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("SurfaceGui") then
			child.LightInfluence = 0.3 -- your own cards stay readable in the dim room
		end
	end
	local face = CardFactory.faceOf(part)
	assert(face, "a known card has a printed face")
	-- special cards already carry an outline; plain ones get one to switch on when playable
	local edge = face:FindFirstChildOfClass("UIStroke") or newEdge(face)
	part.CFrame = start
	part.Parent = Scene.handFolder
	local shadow, shadowFace = newShadow(part)
	return {
		card = card,
		part = part,
		face = face,
		edge = edge,
		shadow = shadow,
		shadowFace = shadowFace,
		style = "normal",
		setup = false,
		index = 1,
		count = 1,
		group = 1,
		groupCount = 1,
		depth = 1,
		offset = 0,
		scale = 1,
		sized = 1,
		slotIndex = nil,
		stageIndex = nil,
		stageCount = 0,
		rest = start,
		stackRest = start,
		target = start,
		position = start.Position,
		velocity = Vector3.zero,
		rotation = start.Rotation,
		holdUntil = holdUntil,
		shakeUntil = 0,
		thrownUntil = nil,
	}
end

return HandCard
