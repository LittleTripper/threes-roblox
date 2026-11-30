--!strict
--[[
	Scene — which table you are sitting at, and where things go on it.

	Every other Table module reads the current table from here. All poses are worked
	out from the table's origin and your seat, so the same code serves every table
	and every chair. Cards on the table always face the local player.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Layout = require(shared:WaitForChild("TableLayout"))

local FACE_YAW = math.pi * 1.5 -- turns a card so the local player reads it upright
local DECK_CARD = 0.014 -- thickness of one card in the draw stack
local PILE_FAN = 4 -- how many of the newest pile cards are fanned out
local PILE_FAN_STEP = 0.95
local OWN_SLOT_INSET = 2.4 -- your own saved row sits this much nearer the middle, clear of your hand
local SIDE_SLOT_EXTRA = 0.65 -- extra spacing for rows seen side-on, where cards run long-ways
local OPPONENT_HAND = Vector3.new(0, 0.78, 7.0) -- where an opponent's fan is held, in their seat's frame
local OPPONENT_TILT = math.rad(74)

local Scene = {
	FACE_YAW = FACE_YAW,
	DECK_CARD = DECK_CARD,
	HAND_ROW = 5.3, -- how far from the table's centre your hand lies
	OPPONENT_CARD_SCALE = 0.55, -- other players' held cards are smaller than table cards
	ANIMAL_RADIUS = 8.9, -- how far from the centre the animals sit

	entered = false,
	tableModel = nil :: Model?,
	origin = CFrame.new(), -- centre of the felt
	seatCount = 4,
	you = 1,

	cardsFolder = nil :: Folder?, -- every card on the table except your hand
	handFolder = nil :: Folder?,
	fxFolder = nil :: Folder?,
	lightsFolder = nil :: Folder?,
}

-- A frame at the table's centre whose +Z points at seat p.
function Scene.seatFrame(p: number): CFrame
	return Layout.seatFrame(Scene.origin, p, Scene.seatCount)
end

function Scene.yourFrame(): CFrame
	return Scene.seatFrame(Scene.you)
end

-- A card lying at (x, y, z) of `frame`, turned so the local player can read it.
function Scene.flat(frame: CFrame, x: number, y: number, z: number, faceUp: boolean, yaw: number?): CFrame
	local position = (frame * CFrame.new(x, y, z)).Position
	local cf = CFrame.new(position) * Scene.yourFrame().Rotation * CFrame.Angles(0, FACE_YAW + (yaw or 0), 0)
	if not faceUp then
		cf *= CFrame.Angles(0, 0, math.pi)
	end
	return cf
end

-- Card i of a pile of `total`. The newest few fan out to the right; older ones stack,
-- each a little crooked, the way thrown cards land.
function Scene.pilePose(i: number, total: number): CFrame
	local fanStart = math.max(1, total - (PILE_FAN - 1))
	local k = math.max(0, i - fanStart)
	local yaw = math.rad(((i * 53) % 29) - 14)
	local jitter = (((i * 31) % 7) - 3) * 0.05
	return Scene.flat(Scene.yourFrame(), -0.6 + k * PILE_FAN_STEP, 0.03 + 0.05 * i, -0.3 + jitter, true, yaw)
end

-- Just above where the next card would land on the pile.
function Scene.pileTopPosition(): Vector3
	return (Scene.yourFrame() * CFrame.new(1.0, 0.4, -0.3)).Position
end

function Scene.deckHeight(count: number): number
	return math.max(0.05, DECK_CARD * count)
end

function Scene.drawPose(count: number): CFrame
	return Scene.flat(Scene.yourFrame(), -2.75, Scene.deckHeight(count) / 2, -0.3, false, 0)
end

-- One of seat p's three table cards (their saved row when face up, their blind row when not).
function Scene.slotPose(p: number, slot: number, faceUp: boolean): CFrame
	local frame = Scene.seatFrame(p)
	local sideways = 1 - math.abs(frame.RightVector:Dot(Scene.yourFrame().RightVector))
	local spacing = Layout.SLOT_SPACING + SIDE_SLOT_EXTRA * sideways
	local radius = if p == Scene.you then Layout.SLOT_RADIUS - OWN_SLOT_INSET else Layout.SLOT_RADIUS
	return Scene.flat(
		frame,
		(slot - 2) * spacing + (if faceUp then 0.1 else 0),
		if faceUp then 0.09 else 0.03,
		radius,
		faceUp,
		if faceUp then math.rad(((slot * 7) % 9) - 4) else 0
	)
end

-- Card i of the small fan an opponent holds low in front of their chest.
function Scene.opponentHandPose(p: number, i: number, count: number): CFrame
	local shown = math.min(count, 12)
	local spread = math.min(0.42, 2.7 / shown)
	local x = (i - (shown + 1) / 2) * spread
	return Scene.seatFrame(p)
		* CFrame.new(x, OPPONENT_HAND.Y - math.abs(x) * 0.08, OPPONENT_HAND.Z + math.abs(x) * 0.1 + i * 0.006)
		* CFrame.Angles(OPPONENT_TILT, 0, 0)
		* CFrame.Angles(0, math.rad(-x * 13), 0)
		* CFrame.Angles(0, math.pi / 2, 0)
end

-- Where cards travel to and from for seat p's hand.
function Scene.handCenter(p: number): CFrame
	if p == Scene.you then
		return Scene.flat(Scene.yourFrame(), 0, 0.3, Scene.HAND_ROW + 0.3, true, 0)
	end
	return Scene.seatFrame(p)
		* CFrame.new(OPPONENT_HAND)
		* CFrame.Angles(OPPONENT_TILT, 0, 0)
		* CFrame.Angles(0, math.pi / 2, 0)
end

return Scene
