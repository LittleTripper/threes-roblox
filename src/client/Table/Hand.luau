--!strict
--[[
	Hand — your own cards, lying face up on the table in front of you.

	Layout: one small stack per card number, lowest to highest, in an arc along your
	edge of the table. A card you tap is pulled out into a clear row in front of the
	hand, standing up to face you.

	Feel: every card rides on a spring toward where it belongs, so it starts fast,
	overshoots a little and settles. Taps and hover are judged against where cards
	belong, never where they are mid-flight, so the card you aim at is the card you get.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Layout = require(shared:WaitForChild("TableLayout"))
local Types = require(shared:WaitForChild("Types"))
local CardFactory = require(script.Parent.CardFactory)
local HandCard = require(script.Parent.HandCard)
local Scene = require(script.Parent.Scene)

type Card = Types.Card
type Entry = HandCard.Entry

-- layout
-- The row of your cards. Every card always shows the number in its corner: a card of a
-- new number sits at least RANK_STEP_MIN to the right of the one before, a further card of
-- the same number SAME_STEP. With room to spare, numbers spread out to RANK_STEP_MAX; when
-- the row would be wider than ROW_WIDTH the cards themselves are drawn smaller, down to
-- SMALLEST, and only past that do the gaps close up.
local ROW_WIDTH = 10.4 -- studs the row may span, card edge to card edge
local RANK_STEP_MAX = 1.96 -- studs between two numbers when there is room (clear of each other)
local RANK_STEP_MIN = 0.92 -- and at the least: enough to read the corner
local SAME_STEP = 0.52 -- studs between two cards of the same number, at the least
local SAME_STEP_MAX = 1.25 -- and when there is room: most of both cards shows
local SMALLEST = 0.56 -- the smallest a card in the row is drawn
local STACK_BACK = 0.04 -- each further card of a number sits a touch up the table
local LAYER = 0.035 -- height between one card and the next, so none ever cuts another
local REST_HEIGHT = 0.05
local SLOT_LIFT = 0.12 -- a card moved to your saved row during setup floats just over its slot
local STAGE_SCALE = 0.88 -- pulled-out cards are drawn a little smaller, so less lies hidden behind them
local STAGE_SPACING = 1.95 * STAGE_SCALE -- they stand side by side, never overlapping
local STAGE_HEIGHT = 0.6 -- the lowest they stand: low enough that the pile stays in view behind them
local STAGE_INSET = 1.5 -- how far in front of the hand row they stand: short of the pile, clear of most of the hand
local STAGE_TILT = math.rad(20)
local STAGE_CLEAR = 0.14 -- their near edge stays this far above the highest card lying in the hand
local HOVER_LIFT = 0.22
local TOUCH_MARGIN = 0.18 -- studs of forgiveness around every tap target

-- motion
local STIFFNESS = 420 -- quick, with one small overshoot
local DAMPING = 30
local SPRING_STEP = 1 / 240 -- longest slice the springs are integrated over (see step)
local LONGEST_FRAME = 1 / 15
local TURN_RATE = 22 -- how fast a card turns to its target facing
local TRAVEL_RISE = 0.32 -- a card with far to go rises this much per stud of distance,
local TRAVEL_RISE_MAX = 1.4 -- so it passes over the others instead of through them
local LEAN_PER_SPEED = 0.022 -- radians a sliding card tips back, per stud/second
local LEAN_MAX = 0.32
local LEAN_MAX_BIG_HAND = 0.1 -- big hands lean less so neighbours do not cut into each other
local BIG_HAND = 4
local BREATHE = 0.035 -- a pulled-out card bobs this much so it reads as held, not parked
local SHAKE_SECONDS = 0.3
local THROW_SECONDS = 0.7 -- how long an anticipated play waits for the server before coming back
local DEAL_STAGGER = 0.13 -- seconds between new cards leaving, when there are few
local DEAL_SPREAD = 0.8 -- and the most a whole batch may take

export type Style = HandCard.Style
-- What a tap on the hand landed on: "hand" | "staged" | "spent" | "slot" (see cardAt).
-- Declared as string because the type checker widens literal unions across modules.
export type Hit = string

local Hand = {}

local entries: { [number]: Entry } = {}
local hoveredId: number? = nil
local liftOff: CFrame? = nil -- where the next new cards start from

----------------------------------------------------------------------
-- where cards belong
----------------------------------------------------------------------

local function stackPose(entry: Entry): CFrame
	-- the row bends round the table: a distance along it is an angle about the middle
	local angle = entry.offset / Scene.HAND_ROW
	local crooked = math.rad(((entry.card.id * 37) % 7) - 3) -- as if put down by hand
	local away = (entry.depth - 1) * STACK_BACK * entry.scale
	return Scene.yourFrame()
		* CFrame.Angles(0, angle, 0)
		* CFrame.new(0, REST_HEIGHT + entry.index * LAYER, Scene.HAND_ROW - away)
		* CFrame.Angles(0, Scene.FACE_YAW + crooked, 0)
end

-- Sets out the row: gives every card in it (in order) its place along the row and the
-- size it is drawn at. `row` is the cards still lying in the hand, left to right.
local function layOut(row: { Entry })
	local across = Layout.CARD_SIZE.Z -- a card lies end-on to you: this is its width in the row
	local ranks, sames = 0, 0
	for i = 2, #row do
		if row[i].depth == 1 then
			ranks += 1
		else
			sames += 1
		end
	end
	-- spread out while there is room; then close the gaps between numbers to their least;
	-- then draw the cards smaller; and only then let the gaps close further
	local rankStep = RANK_STEP_MAX
	if ranks > 0 then
		rankStep = math.clamp((ROW_WIDTH - across - sames * SAME_STEP) / ranks, RANK_STEP_MIN, RANK_STEP_MAX)
	end
	-- whatever room is left once the numbers are apart goes to cards of the same number
	local sameStep = SAME_STEP
	if sames > 0 then
		sameStep = math.clamp((ROW_WIDTH - across - ranks * rankStep) / sames, SAME_STEP, SAME_STEP_MAX)
	end
	local width = across + ranks * rankStep + sames * sameStep
	local scale = math.clamp(ROW_WIDTH / width, SMALLEST, 1)
	local squeeze = 1
	if width * scale > ROW_WIDTH then
		squeeze = (ROW_WIDTH - across * scale) / ((width - across) * scale)
	end
	local x = 0
	local places: { number } = {}
	for i, entry in ipairs(row) do
		if i > 1 then
			x += (if entry.depth == 1 then rankStep else sameStep) * scale * squeeze
		end
		places[i] = x
	end
	for i, entry in ipairs(row) do
		entry.offset = places[i] - x / 2
		entry.scale = scale
	end
end

-- Draws a card at the size it should be now: full size in the saved row, a set size while
-- pulled out, the row's size otherwise.
local function resize(entry: Entry)
	local wanted = if entry.slotIndex then 1 elseif entry.stageIndex then STAGE_SCALE else entry.scale
	if wanted ~= entry.sized then
		CardFactory.rescale(entry.part, entry.sized, wanted, 0.02)
		entry.sized = wanted
	end
end

-- `handCount` is how many cards you hold: each lies a layer higher than the last, and a
-- pulled-out card tips its near edge down over them, so it stands high enough to clear
-- the top one instead of cutting into it.
local function stagePose(stageIndex: number, stageCount: number, handCount: number): CFrame
	local x = (stageIndex - (stageCount + 1) / 2) * STAGE_SPACING
	local handTop = REST_HEIGHT + handCount * LAYER
	local dip = math.sin(STAGE_TILT) * Layout.CARD_SIZE.X * STAGE_SCALE / 2 -- how far the near edge hangs below the middle
	local height = math.max(STAGE_HEIGHT, handTop + dip + STAGE_CLEAR)
	return Scene.yourFrame()
		* CFrame.new(x, height, Scene.HAND_ROW - STAGE_INSET)
		* CFrame.Angles(STAGE_TILT, 0, 0)
		* CFrame.Angles(0, Scene.FACE_YAW, 0)
end

local function restPose(entry: Entry): CFrame
	if entry.slotIndex then
		return Scene.slotPose(Scene.you, entry.slotIndex, true) + Vector3.new(0, SLOT_LIFT, 0)
	elseif entry.stageIndex then
		return stagePose(entry.stageIndex, entry.stageCount, entry.count)
	end
	return stackPose(entry)
end

local function targetPose(entry: Entry): CFrame
	if hoveredId == entry.card.id and not entry.slotIndex then
		return entry.rest * CFrame.new(0, HOVER_LIFT, 0) -- "this one"
	end
	return entry.rest
end

local function retarget()
	for _, entry in entries do
		if not entry.thrownUntil then
			entry.target = targetPose(entry)
		end
	end
end

----------------------------------------------------------------------
-- the hand as a whole
----------------------------------------------------------------------

-- New cards will lift off from here (the pile, your saved row) instead of the deck.
-- Applies to the next setHand only.
function Hand.liftOffFrom(pose: CFrame)
	liftOff = pose
end

-- Shows exactly these cards, in this order (sorted, so equal numbers are neighbours).
-- `setup` is true while you are choosing saved cards: selected cards then go to your
-- saved row instead of being pulled out. `deckTop` is where cards drawn from the deck start.
function Hand.set(cards: { Card }, styles: { [number]: Style }, setup: boolean, deckTop: CFrame)
	if not Scene.entered then
		return
	end
	local now = os.clock()
	local keep: { [number]: boolean } = {}
	local stagger = math.min(DEAL_STAGGER, DEAL_SPREAD / math.max(#cards, 1))
	local arrivals, chosen = 0, 0
	for index, card in ipairs(cards) do
		keep[card.id] = true
		local entry = entries[card.id]
		if not entry then
			local start = if liftOff then liftOff + Vector3.new(0, 0.5 + arrivals * 0.04, 0) else deckTop
			entry = HandCard.new(card, start, now + arrivals * stagger)
			entries[card.id] = entry
			arrivals += 1
		end
		entry.style = styles[card.id] or "normal"
		entry.setup = setup
		entry.index = index
		entry.count = #cards
		entry.slotIndex = nil
		entry.stageIndex = nil
		if entry.style == "selected" then
			chosen += 1
			if setup then
				entry.slotIndex = chosen
			else
				entry.stageIndex = chosen
			end
		end
		HandCard.restyle(entry)
	end
	liftOff = nil

	-- stacks: one per number, skipping cards already moved to the saved row
	local group, depth = 0, 0
	local lastRank: number? = nil
	local row: { Entry } = {}
	for _, card in ipairs(cards) do
		local entry = entries[card.id]
		if not entry.slotIndex then
			table.insert(row, entry)
			if card.rank ~= lastRank then
				group += 1
				depth = 0
				lastRank = card.rank
			end
			depth += 1
			entry.group, entry.depth = group, depth
		end
	end
	layOut(row)
	for _, card in ipairs(cards) do
		local entry = entries[card.id]
		entry.groupCount = math.max(group, 1)
		entry.stageCount = if setup then 0 else chosen
		resize(entry)
		entry.stackRest = stackPose(entry)
		entry.rest = restPose(entry)
		entry.target = targetPose(entry)
		entry.thrownUntil = nil
	end

	for id, entry in entries do
		if not keep[id] then
			entry.part:Destroy()
			entries[id] = nil
		end
	end
end

-- Where a card of yours belongs right now (in the row, pulled out, or in your saved row).
function Hand.placeOf(cardId: number): Vector3?
	local entry = entries[cardId]
	return if entry then entry.rest.Position else nil
end

function Hand.clear()
	for _, entry in entries do
		entry.part:Destroy()
	end
	table.clear(entries)
	hoveredId = nil
	liftOff = nil
end

-- A quick side-to-side wobble: "not that one".
function Hand.shake(cardId: number)
	local entry = entries[cardId]
	if entry then
		entry.shakeUntil = os.clock() + SHAKE_SECONDS
	end
end

-- Starts cards toward `target` the instant you commit, before the server answers.
-- If no answer comes they return by themselves.
function Hand.throwToward(cardIds: { number }, target: CFrame)
	local now = os.clock()
	for _, cardId in ipairs(cardIds) do
		local entry = entries[cardId]
		if entry then
			entry.target = target
			entry.thrownUntil = now + THROW_SECONDS
			entry.holdUntil = 0
		end
	end
end

-- Takes a card out of the hand (it has been played). Returns where it was, or nil.
function Hand.remove(cardId: number): CFrame?
	local entry = entries[cardId]
	if not entry then
		return nil
	end
	local where = entry.part.CFrame
	entry.part:Destroy()
	entries[cardId] = nil
	return where
end

----------------------------------------------------------------------
-- taps and hover
----------------------------------------------------------------------

-- How far along `ray` it meets a card lying at `pose`, or nil if it misses.
local function hitDistance(pose: CFrame, ray: Ray, scale: number): number?
	local normal = pose.UpVector
	local facing = ray.Direction:Dot(normal)
	if math.abs(facing) < 1e-4 then
		return nil
	end
	local distance = (pose.Position - ray.Origin):Dot(normal) / facing
	if distance <= 0 then
		return nil
	end
	local point = pose:PointToObjectSpace(ray.Origin + ray.Direction * distance)
	local inside = math.abs(point.X) <= Layout.CARD_SIZE.X * scale / 2 + TOUCH_MARGIN
		and math.abs(point.Z) <= Layout.CARD_SIZE.Z * scale / 2 + TOUCH_MARGIN
	return if inside then distance else nil
end

-- What in your hand a ray from the camera hits. Returns a card id and what it was:
--   "staged"  a pulled-out card
--   "slot"    a card in your saved row during setup
--   "hand"    a stack that still has a card to pull; the id is that card
--   "spent"   a stack whose cards are all pulled out already
function Hand.cardAt(ray: Ray): (number?, Hit?)
	-- cards standing or lifted out of the hand are in front of everything else
	local nearestId: number? = nil
	local nearest = math.huge
	for id, entry in entries do
		if entry.stageIndex or entry.slotIndex then
			local distance = hitDistance(entry.rest, ray, if entry.stageIndex then STAGE_SCALE else 1)
			if distance and distance < nearest then
				nearestId, nearest = id, distance
			end
		end
	end
	if nearestId then
		local where: Hit = if entries[nearestId].slotIndex then "slot" else "staged"
		return nearestId, where
	end
	-- then the stacks: where they overlap, the one lying on top wins, as it looks
	local hit: Entry? = nil
	for _, entry in entries do
		if
			not entry.slotIndex
			and (not hit or entry.index > hit.index)
			and hitDistance(entry.stackRest, ray, entry.scale)
		then
			hit = entry
		end
	end
	if not hit then
		return nil, nil
	end
	local top: Entry? = nil
	for _, entry in entries do
		local available = entry.group == hit.group and not entry.slotIndex and not entry.stageIndex
		if available and (not top or entry.depth > top.depth) then
			top = entry
		end
	end
	local where: Hit = if top then "hand" else "spent"
	return (top or hit).card.id, where
end

-- Tells the hand which card the pointer is over (nil for none).
function Hand.hover(cardId: number?)
	if cardId ~= hoveredId then
		hoveredId = cardId
		retarget()
	end
end

----------------------------------------------------------------------
-- every frame
----------------------------------------------------------------------

function Hand.step(dt: number)
	local frame = math.min(dt, LONGEST_FRAME)
	local now = os.clock()
	-- A stiff spring stepped once per frame blows up when a frame runs long, so each
	-- frame is cut into slices short enough to stay stable at any frame rate.
	local slices = math.max(1, math.ceil(frame / SPRING_STEP))
	local h = frame / slices
	local centre = Scene.yourFrame().Position
	local feltY = centre.Y + 0.02
	local halfLength = Layout.CARD_SIZE.X / 2

	for _, entry in entries do
		if entry.thrownUntil and now > entry.thrownUntil then
			entry.thrownUntil = nil
			entry.target = targetPose(entry)
		end
		local position, velocity = entry.position, entry.velocity
		local goal = entry.target.Position
		if now < entry.holdUntil then
			goal = position -- waiting its turn to leave
		end
		if entry.stageIndex then
			goal += Vector3.new(0, math.sin(now * 2.4 + entry.card.id) * BREATHE, 0)
		end
		local gap = Vector3.new(goal.X - position.X, 0, goal.Z - position.Z).Magnitude
		goal += Vector3.new(0, math.min(gap * TRAVEL_RISE, TRAVEL_RISE_MAX), 0)
		for _ = 1, slices do
			velocity += ((goal - position) * STIFFNESS - velocity * DAMPING) * h
			position += velocity * h
		end

		local facing = entry.target.Rotation
		if now < entry.shakeUntil then
			facing *= CFrame.Angles(0, math.sin(now * 60) * 0.12, 0)
		end
		local rotation = entry.rotation:Lerp(facing, 1 - math.exp(-TURN_RATE * frame))
		entry.position, entry.velocity, entry.rotation = position, velocity, rotation

		-- a sliding card tips back against its slide, and rides up so it never cuts the felt
		local slide = Vector3.new(velocity.X, 0, velocity.Z)
		local speed = slide.Magnitude
		local lean = CFrame.identity
		local rise = 0
		if speed > 0.05 then
			local limit = if entry.count > BIG_HAND then LEAN_MAX_BIG_HAND else LEAN_MAX
			local amount = math.clamp(speed * LEAN_PER_SPEED, 0, limit)
			lean = CFrame.fromAxisAngle(Vector3.yAxis:Cross(slide.Unit), -amount)
			rise = math.sin(amount) * halfLength
		end
		entry.part.CFrame = CFrame.new(position + Vector3.new(0, rise, 0)) * lean * rotation

		-- the shadow slides away from the lamp (which hangs over the middle) as the card lifts
		local height = math.max(position.Y + rise - feltY, 0)
		local away = Vector3.new(position.X - centre.X, 0, position.Z - centre.Z)
		local offset = if away.Magnitude > 0.01 then away.Unit * height * 0.55 else Vector3.zero
		local right = rotation.RightVector * Vector3.new(1, 0, 1)
		if right.Magnitude > 0.01 then
			entry.shadow.CFrame =
				CFrame.fromMatrix(Vector3.new(position.X, feltY, position.Z) + offset, right.Unit, Vector3.yAxis)
		end
		local spread = 1 + height * 0.28
		local shade = spread * entry.sized
		entry.shadow.Size = Vector3.new(Layout.CARD_SIZE.X * shade, 0.02, Layout.CARD_SIZE.Z * shade)
		entry.shadowFace.BackgroundTransparency = math.clamp(0.5 + height * 0.42, 0.5, 0.94)
	end
end

return Hand
