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
local Scene = require(script.Parent.Scene)

type Card = Types.Card

-- layout
local ARC_FEW = 1.3 -- radians the row of stacks may span with a few numbers in hand
local ARC_MANY = 1.75 -- and with more than MANY_STACKS
local MANY_STACKS = 6
local STACK_STEP_MAX = 0.37 -- radians between neighbouring stacks, at most
local STACK_SIDE = 0.52 -- each further card of a number sits this far right of the one below,
local STACK_BACK = 0.04 -- and a touch up the table, so every corner number shows and you can count them
local LAYER = 0.035 -- height between one card and the next, so none ever cuts another
local REST_HEIGHT = 0.05
local SLOT_LIFT = 0.12 -- a card moved to your saved row during setup floats just over its slot
local STAGE_SPACING = 1.95 -- pulled-out cards stand side by side, never overlapping
local STAGE_HEIGHT = 0.6 -- low enough that the pile stays in view behind them
local STAGE_INSET = 1.15 -- how far in front of the hand row they stand
local STAGE_TILT = math.rad(26)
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

-- look
local SELECTED_TINT = Color3.fromRGB(255, 240, 190)
local SHADOW_PIXELS = 20

export type Style = "normal" | "legal" | "selected" | "dim"
-- What a tap on the hand landed on: "hand" | "staged" | "spent" | "slot" (see cardAt).
-- Declared as string because the type checker widens literal unions across modules.
export type Hit = string

type Entry = {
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

local Hand = {}

local entries: { [number]: Entry } = {}
local hoveredId: number? = nil
local liftOff: CFrame? = nil -- where the next new cards start from

----------------------------------------------------------------------
-- where cards belong
----------------------------------------------------------------------

local function stackPose(entry: Entry): CFrame
	local groups = entry.groupCount
	local arc = if groups > MANY_STACKS then ARC_MANY else ARC_FEW
	local step = math.min(STACK_STEP_MAX, arc / math.max(groups - 1, 1))
	local angle = (entry.group - (groups + 1) / 2) * step
	local crooked = math.rad(((entry.card.id * 37) % 7) - 3) -- as if put down by hand
	local across = (entry.depth - 1) * STACK_SIDE
	local away = (entry.depth - 1) * STACK_BACK
	return Scene.yourFrame()
		* CFrame.Angles(0, angle, 0)
		* CFrame.new(across, REST_HEIGHT + entry.index * LAYER, Scene.HAND_ROW - away)
		* CFrame.Angles(0, Scene.FACE_YAW + crooked, 0)
end

local function stagePose(stageIndex: number, stageCount: number): CFrame
	local x = (stageIndex - (stageCount + 1) / 2) * STAGE_SPACING
	return Scene.yourFrame()
		* CFrame.new(x, STAGE_HEIGHT, Scene.HAND_ROW - STAGE_INSET)
		* CFrame.Angles(STAGE_TILT, 0, 0)
		* CFrame.Angles(0, Scene.FACE_YAW, 0)
end

local function restPose(entry: Entry): CFrame
	if entry.slotIndex then
		return Scene.slotPose(Scene.you, entry.slotIndex, true) + Vector3.new(0, SLOT_LIFT, 0)
	elseif entry.stageIndex then
		return stagePose(entry.stageIndex, entry.stageCount)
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
-- how cards look
----------------------------------------------------------------------

local function restyle(entry: Entry)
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

local function newEntry(card: Card, start: CFrame, holdUntil: number): Entry
	local part = CardFactory.new(card)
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
			entry = newEntry(card, start, now + arrivals * stagger)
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
		restyle(entry)
	end
	liftOff = nil

	-- stacks: one per number, skipping cards already moved to the saved row
	local group, depth = 0, 0
	local lastRank: number? = nil
	for _, card in ipairs(cards) do
		local entry = entries[card.id]
		if not entry.slotIndex then
			if card.rank ~= lastRank then
				group += 1
				depth = 0
				lastRank = card.rank
			end
			depth += 1
			entry.group, entry.depth = group, depth
		end
	end
	for _, card in ipairs(cards) do
		local entry = entries[card.id]
		entry.groupCount = math.max(group, 1)
		entry.stageCount = if setup then 0 else chosen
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
local function hitDistance(pose: CFrame, ray: Ray): number?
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
	local inside = math.abs(point.X) <= Layout.CARD_SIZE.X / 2 + TOUCH_MARGIN
		and math.abs(point.Z) <= Layout.CARD_SIZE.Z / 2 + TOUCH_MARGIN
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
			local distance = hitDistance(entry.rest, ray)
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
		if not entry.slotIndex and (not hit or entry.index > hit.index) and hitDistance(entry.stackRest, ray) then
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
		entry.shadow.Size = Vector3.new(Layout.CARD_SIZE.X * spread, 0.02, Layout.CARD_SIZE.Z * spread)
		entry.shadowFace.BackgroundTransparency = math.clamp(0.5 + height * 0.42, 0.5, 0.94)
	end
end

return Hand
