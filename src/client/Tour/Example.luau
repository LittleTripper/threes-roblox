--!strict
--[[
	Example — a card table with a game laid out on it, for the tour to film.

		local example = Example.build()   -- nil if the club's tables have not arrived
		example.frame                      -- on the felt, +Z toward "your" chair
		example.destroy()

	The club's real tables are bare until somebody deals, so the tour cannot explain a
	game by looking at one. This is a copy of a table that only this player can see,
	standing apart from the club, with a hand in the middle of being played: a deck, a
	pile, three animals holding cards, everyone's saved and face-down cards, and "your"
	hand lying face up in front of the empty chair the camera looks over.

	Nothing here can be played: the cards are placed once and left.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Layout = require(shared:WaitForChild("TableLayout"))
local Looks = require(shared:WaitForChild("Looks"))
local Types = require(shared:WaitForChild("Types"))

local CardFactory = require(script.Parent.Parent.Table.CardFactory)
local Scene = require(script.Parent.Parent.Table.Scene)

type Card = Types.Card

export type Built = { frame: CFrame, destroy: () -> () }

local SOURCE_TABLE = "ThreesTable1"
local NAME = "ThreesExample"
local APART = Vector3.new(0, -400, 0) -- well away from the club; where the practice table later stands
local TABLE_WAIT_SECONDS = 8
local SEATS = 4
local YOU = 1 -- the empty chair the camera looks over
local LAMP_HEIGHT = 9
local HAND_STEP = 1.95 -- studs between the cards of your hand
local HAND_HEIGHT = 0.05

local HEARTS, DIAMONDS, CLUBS, SPADES = 1, 2, 3, 4
local JACK, QUEEN, KING, ACE = 11, 12, 13, 14

-- The hand being played. Your cards show one of each special card (2, 7 and 10).
local DECK_CARDS = 18
local PILE = { { 5, CLUBS }, { 8, DIAMONDS }, { 9, SPADES } }
local YOUR_HAND = { { 4, HEARTS }, { 2, DIAMONDS }, { 7, SPADES }, { 10, CLUBS }, { JACK, SPADES } }
local SAVED = {
	[1] = { { ACE, HEARTS }, { KING, CLUBS }, { 10, DIAMONDS } },
	[2] = { { QUEEN, HEARTS }, { 2, CLUBS }, { 9, DIAMONDS } },
	[3] = { { KING, SPADES }, { ACE, CLUBS }, { 8, HEARTS } },
	[4] = { { JACK, DIAMONDS }, { 10, SPADES }, { QUEEN, CLUBS } },
}
local HELD = { [2] = 3, [3] = 4, [4] = 3 } -- cards in each animal's hand
local ANIMALS = { [2] = "clover", [3] = "bruno", [4] = "rusty" } -- characters, by wardrobe id

local Example = {}

local function card(spec: { number }, id: number): Card
	return { id = id, rank = spec[1], suit = spec[2] }
end

-- A copy of a club table with nobody at it and nothing that can be used.
local function copyTable(): Model?
	local source = workspace:WaitForChild(SOURCE_TABLE, TABLE_WAIT_SECONDS)
	if not source or not source:IsA("Model") then
		return nil
	end
	local copy = source:Clone()
	copy.Name = NAME
	for _, item in ipairs(copy:GetDescendants()) do
		if item:IsA("ProximityPrompt") or item:IsA("BaseScript") then
			item:Destroy()
		elseif item:IsA("Seat") then
			item.Disabled = true
		end
	end
	for p = 1, SEATS do
		local sitting = copy:FindFirstChild("Bot" .. p)
		if sitting then
			sitting:Destroy() -- whoever happened to be at the real table
		end
	end
	copy:PivotTo(copy:GetPivot() + APART)
	return copy
end

local function seatAnimals(copy: Model, origin: BasePart)
	local portraits = ReplicatedStorage:FindFirstChild(Looks.PORTRAITS)
	if not portraits then
		return
	end
	for p, id in pairs(ANIMALS) do
		local portrait = portraits:FindFirstChild(id)
		local chair = copy:FindFirstChild("Seat" .. p)
		if portrait and portrait:IsA("Model") and chair and chair:IsA("BasePart") then
			local animal = portrait:Clone()
			animal.Name = "Bot" .. p
			local sat = chair.Position + Vector3.new(0, chair.Size.Y / 2, 0)
			animal:PivotTo(CFrame.lookAt(sat, Vector3.new(origin.Position.X, sat.Y, origin.Position.Z)))
			animal.Parent = copy
		end
	end
end

local function light(copy: Model, origin: BasePart)
	local lamp = Instance.new("Part")
	lamp.Name = "ExampleLamp"
	lamp.Size = Vector3.one * 0.2
	lamp.Transparency = 1
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.CanTouch = false
	lamp.CanQuery = false
	lamp.CFrame = origin.CFrame * CFrame.new(0, LAMP_HEIGHT, 0)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 226, 180)
	glow.Brightness = 3
	glow.Range = 40
	glow.Shadows = false
	glow.Parent = lamp
	lamp.Parent = copy
end

-- Lays the cards out. Scene's poses are measured from whichever table it is pointed at,
-- so it is pointed at the copy while the cards go down and then put back as it was.
local function layCards(copy: Model, origin: BasePart)
	local folder = Instance.new("Folder")
	folder.Name = "Cards"
	folder.Parent = copy
	local wasOrigin, wasYou, wasSeats = Scene.origin, Scene.you, Scene.seatCount
	Scene.origin, Scene.you, Scene.seatCount = origin.CFrame * CFrame.new(0, -0.1, 0), YOU, SEATS

	local nextId = 0
	local function put(spec: { number }?, pose: CFrame): BasePart
		nextId += 1
		local part = CardFactory.new(if spec then card(spec, nextId) else nil)
		part.CFrame = pose
		part.Parent = folder
		return part
	end

	local deck = put(nil, Scene.drawPose(DECK_CARDS))
	deck.Size = Vector3.new(Layout.CARD_SIZE.X, Scene.deckHeight(DECK_CARDS), Layout.CARD_SIZE.Z)
	for i, spec in ipairs(PILE) do
		put(spec, Scene.pilePose(i, #PILE))
	end
	for p = 1, SEATS do
		for slot = 1, 3 do
			put(nil, Scene.slotPose(p, slot, false))
			put(SAVED[p][slot], Scene.slotPose(p, slot, true))
		end
		local held = HELD[p]
		for i = 1, held or 0 do
			local back = put(nil, Scene.opponentHandPose(p, i, held))
			CardFactory.resize(back, Scene.OPPONENT_CARD_SCALE, Layout.CARD_SIZE.Y)
		end
	end
	for i, spec in ipairs(YOUR_HAND) do
		local x = (i - (#YOUR_HAND + 1) / 2) * HAND_STEP
		put(spec, Scene.flat(Scene.yourFrame(), x, HAND_HEIGHT, Scene.HAND_ROW, true, math.rad((i * 5) % 7 - 3)))
	end

	local frame = Scene.yourFrame()
	Scene.origin, Scene.you, Scene.seatCount = wasOrigin, wasYou, wasSeats
	return frame
end

function Example.build(): Built?
	local copy = copyTable()
	local origin = copy and copy:FindFirstChild("Origin")
	if not copy or not origin or not origin:IsA("BasePart") then
		if copy then
			copy:Destroy()
		end
		return nil
	end
	seatAnimals(copy, origin)
	light(copy, origin)
	local frame = layCards(copy, origin)
	copy.Parent = workspace
	return {
		frame = frame,
		destroy = function()
			copy:Destroy()
		end,
	}
end

return Example
