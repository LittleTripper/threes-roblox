--!strict
--[[
	TableCards — every card on the table that is not in your hand, and how one
	is put there. The table's state (sync) and its moments (Playback) both work
	on these.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Layout = require(shared:WaitForChild("TableLayout"))
local Types = require(shared:WaitForChild("Types"))

local CardFactory = require(script.Parent.CardFactory)
local Scene = require(script.Parent.Scene)

type Card = Types.Card

local OPPONENT_CARD_THICKNESS = 0.03
local SETTLE = TweenInfo.new(0.2)

local TableCards = {
	pile = {} :: { BasePart },
	draw = nil :: BasePart?,
	ups = {} :: { [number]: { [number]: BasePart } },
	downs = {} :: { [number]: { [number]: BasePart } },
	hands = {} :: { [number]: { BasePart } }, -- the fans the other seats hold
}

function TableCards.clear()
	local folder = Scene.cardsFolder
	if folder then
		folder:ClearAllChildren()
	end
	TableCards.pile = {}
	TableCards.draw = nil
	TableCards.ups = {}
	TableCards.downs = {}
	TableCards.hands = {}
end

function TableCards.place(part: BasePart, pose: CFrame): BasePart
	part.CFrame = pose
	part.Parent = Scene.cardsFolder
	return part
end

-- The draw stack: one block as tall as `height`, tappable.
function TableCards.placeDeck(height: number, pose: CFrame): BasePart
	local stack = CardFactory.new(nil)
	stack.Size = Vector3.new(Layout.CARD_SIZE.X, height, Layout.CARD_SIZE.Z)
	stack.CanQuery = true
	stack:SetAttribute("Deck", true)
	TableCards.draw = TableCards.place(stack, pose)
	return stack
end

function TableCards.placeOnPile(card: Card, pose: CFrame): BasePart
	local part = CardFactory.new(card)
	part.CanQuery = true
	part:SetAttribute("Pile", true)
	table.insert(TableCards.pile, part)
	return TableCards.place(part, pose)
end

-- A card back the size opponents hold.
function TableCards.fanCard(): BasePart
	local part = CardFactory.new(nil)
	CardFactory.resize(part, Scene.OPPONENT_CARD_SCALE, OPPONENT_CARD_THICKNESS)
	return part
end

-- Where a card leaves the deck from.
function TableCards.deckTop(): CFrame
	local draw = TableCards.draw
	if draw then
		return draw.CFrame + Vector3.new(0, draw.Size.Y / 2 + 0.5, 0)
	end
	return Scene.drawPose(1) + Vector3.new(0, 0.8, 0)
end

function TableCards.settlePile()
	local total = #TableCards.pile
	for i, part in ipairs(TableCards.pile) do
		if i < total then
			TweenService:Create(part, SETTLE, { CFrame = Scene.pilePose(i, total) }):Play()
		end
	end
end

return TableCards
