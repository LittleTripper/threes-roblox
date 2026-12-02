--!strict
--[[
	Table — the 3D table you sit at.

	Draws the cards from the view the server sends and plays each move as it
	happens: cards thrown onto the pile, lightning for a 10, the pile blown off
	the table, pick-ups, blind flips. It knows nothing the server did not send:
	other players' hands and every face-down card are blank card backs.

	The pieces:
		Scene        which table and seat, and where everything goes
		CardFactory  what a card looks like
		Hand         your own cards: layout, springs, taps
		HandCard     one card in your hand: its look and its state
		TableCards   the cards on the table that are not in your hand
		Playback     one moment at a time: a play, a pick-up, a win
		Motion       cards in flight
		Animals      the house players
		Effects      lightning, shockwaves, sound
		Plates       names over the other seats
		Seat         your camera, lights and controls
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Types = require(shared:WaitForChild("Types"))
local Layout = require(shared:WaitForChild("TableLayout"))

local Animals = require(script.Animals)
local CardFactory = require(script.CardFactory)
local Effects = require(script.Effects)
local Guide = require(script.Guide)
local Hand = require(script.Hand)
local Motion = require(script.Motion)
local Playback = require(script.Playback)
local Plates = require(script.Plates)
local Scene = require(script.Scene)
local Seat = require(script.Seat)
local TableCards = require(script.TableCards)

type Card = Types.Card
type View = Types.View
type GameEvent = Types.GameEvent
type SeatInfo = Types.SeatInfo

local RENDER_STEP = "ThreesTable"
local DECK_SIZE = 52
local WAITING_DECK_HEIGHT = 0.9 -- the deck stands tall in the middle while it waits to be tapped
local WAITING_DECK_BOB = 0.35
local BOB = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local OPPONENT_FAN_MAX = 12 -- most cards drawn in an opponent's fan, however many they hold
local TURN_LIGHT = 5.5
local WAITING_LIGHT = 4.5
local TAP_REACH = 60 -- studs a tap is traced into the scene
local ANTICIPATE_LIFT = 0.9 -- how far above the pile a committed card heads before the server answers
local SPREAD_PER_ROW = 8 -- looking through the pile: cards per row,
local SPREAD_SECONDS = 2.6 -- and how long it stays fanned out
local SPREAD = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local PEEK_LIFT = 1.1 -- studs a peeked card rises
local PEEK_TILT = math.rad(24) -- and tips toward you
local PEEK_RISE = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local Table = {}

local wasYourTurn = false -- so the turn cue sounds once, when the turn comes round to you

-- Taps, reported to whoever owns the game state. `where` says what in the hand was hit:
-- "hand" a stack with a card to pull, "staged" a pulled-out card, "spent" a stack with
-- nothing left to pull, "slot" a card in your saved row during setup.
Table.onCardTapped = nil :: ((cardId: number, where: Hand.Hit) -> ())?
Table.onDownTapped = nil :: ((slot: number) -> ())?
Table.onDeckTapped = nil :: (() -> ())?
Table.onPileTapped = nil :: (() -> ())?
Table.onMissTapped = nil :: (() -> ())? -- a tap that hit nothing
-- While true, a tap on any of your three table stacks (saved card on top or not) is
-- reported as a tap on the face-down card there, ahead of anything else.
Table.choosingSlot = false

local camera = workspace.CurrentCamera :: Camera

----------------------------------------------------------------------
-- putting cards on the table
----------------------------------------------------------------------

local function folderNamed(name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = workspace
	return folder
end

local SLOT_PAD = 0.2 -- studs round a table stack that still count as a tap on it

-- Which of your three table stacks a ray lands on, if any.
local function slotOn(ray: Ray): number?
	for slot = 1, 3 do
		local pose = Scene.slotPose(Scene.you, slot, false)
		local drop = ray.Direction.Y
		if math.abs(drop) > 1e-4 then
			local reach = (pose.Position.Y - ray.Origin.Y) / drop
			if reach > 0 then
				local at = pose:PointToObjectSpace(ray.Origin + ray.Direction * reach)
				local half = Layout.CARD_SIZE / 2
				if math.abs(at.X) <= half.X + SLOT_PAD and math.abs(at.Z) <= half.Z + SLOT_PAD then
					return slot
				end
			end
		end
	end
	return nil
end

----------------------------------------------------------------------
-- sitting down and getting up
----------------------------------------------------------------------

function Table.isAt(model: Instance, seat: number): boolean
	return Scene.entered and Scene.tableModel == model and Scene.you == seat
end

function Table.leave()
	if not Scene.entered then
		return
	end
	Scene.entered = false
	RunService:UnbindFromRenderStep(RENDER_STEP)
	TableCards.clear()
	local fx = Scene.fxFolder
	if fx then
		fx:ClearAllChildren()
	end
	Guide.forget()
	Hand.clear()
	Animals.forget()
	Plates.hide()
	Seat.leave()
end

function Table.enter(model: Model, yourSeat: number)
	Table.leave()
	local origin = model:WaitForChild("Origin") :: BasePart
	Scene.tableModel = model
	Scene.you = yourSeat
	Scene.seatCount = (model:GetAttribute("SeatCount") :: number?) or 4
	Scene.origin = origin.CFrame * CFrame.new(0, -0.1, 0)

	local existing = Scene.cardsFolder
	if not existing or not existing.Parent then
		Scene.cardsFolder = folderNamed("ThreesCards")
		Scene.fxFolder = folderNamed("ThreesEffects")
		Scene.handFolder = folderNamed("ThreesHand")
	end
	Plates.build()
	Seat.take()
	Scene.entered = true

	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		Seat.step(dt)
		Hand.step(dt)
		Animals.step(dt, Seat.eye())
		Plates.step(camera)
		Guide.step(camera)
	end)
end

----------------------------------------------------------------------
-- showing a state
----------------------------------------------------------------------

-- Before a game: an empty table, a deck waiting to be tapped, and who is sitting where.
function Table.showWaiting(seats: { SeatInfo })
	Guide.clear()
	Hand.clear()
	TableCards.clear()
	local stack = TableCards.placeDeck(
		WAITING_DECK_HEIGHT,
		Scene.flat(Scene.yourFrame(), 0, WAITING_DECK_HEIGHT / 2, 0, false, 0)
	)
	local mine = seats[Scene.you]
	local waitingForYou = mine ~= nil and not mine.ready
	if waitingForYou then
		CardFactory.pulse(stack, CardFactory.GOLD)
		TweenService:Create(stack, BOB, { CFrame = stack.CFrame + Vector3.new(0, WAITING_DECK_BOB, 0) }):Play()
	end
	Seat.setAttention(Seat.WAITING_TO_DEAL)
	Seat.light(if waitingForYou then Scene.you else nil, WAITING_LIGHT, true)
	for p, seat in ipairs(seats) do
		Plates.set(p, if seat.empty then "" else seat.name)
		Animals.lookAt(p, nil)
	end
end

-- Rebuilds everything on the table from a view. Your own hand is set separately (setHand).
function Table.sync(view: View, names: { string })
	local you = Scene.you
	local playing = view.phase == "play"
	local yourMove = view.phase == "setup" or (playing and view.turn == you)
	Seat.setAttention(if yourMove then Seat.ON_YOUR_MOVE else Seat.SITTING_BACK)
	local yourTurn = playing and view.turn == you
	if yourTurn and not wasYourTurn then
		Effects.cue("yourTurn")
	end
	wasYourTurn = yourTurn
	TableCards.clear()

	if view.drawCount > 0 then
		TableCards.placeDeck(Scene.deckHeight(view.drawCount), Scene.drawPose(view.drawCount))
	end
	-- A finished game leaves only the face-down cards on the table, turned up (Playback
	-- sweeps the rest away after the win).
	local over = view.phase == "over"
	if not over then
		for i, card in ipairs(view.pile) do
			TableCards.placeOnPile(card, Scene.pilePose(i, #view.pile))
		end
	end

	-- nothing you can play: the pile itself asks to be taken
	local stuck = playing and view.turn == you and view.canPickUp and #(view.legalRanks or {}) == 0
	local topOfPile = TableCards.pile[#TableCards.pile]
	if stuck and topOfPile then
		CardFactory.pulse(topOfPile, CardFactory.ORANGE)
	end
	-- game over: the deck glows; tap it to deal again
	if over then
		local deck = TableCards.draw or TableCards.placeDeck(Scene.deckHeight(DECK_SIZE), Scene.drawPose(DECK_SIZE))
		CardFactory.pulse(deck, CardFactory.GOLD)
	end

	for p, info in ipairs(view.players) do
		local downs: { [number]: BasePart } = {}
		for slot, card in ipairs(info.revealed or {}) do
			if typeof(card) == "table" then
				downs[slot] = TableCards.place(CardFactory.new(card, true), Scene.slotPose(p, slot, true))
			end
		end
		for slot, present in ipairs(info.downs) do
			if present and not over then
				local part = TableCards.place(CardFactory.new(nil), Scene.slotPose(p, slot, false))
				if p == you then
					part.CanQuery = true
					part:SetAttribute("DownSlot", slot)
					if playing and view.turn == you and view.mustFlip then
						CardFactory.pulse(part, CardFactory.GOLD)
					end
				end
				downs[slot] = part
			end
		end
		TableCards.downs[p] = downs

		local ups: { [number]: BasePart } = {}
		for slot, card in ipairs(if over then {} else info.ups) do
			ups[slot] = TableCards.place(CardFactory.new(card, true), Scene.slotPose(p, slot, true))
		end
		TableCards.ups[p] = ups

		local fan: { BasePart } = {}
		if p ~= you then
			for i = 1, if over then 0 else math.min(info.handCount, OPPONENT_FAN_MAX) do
				fan[i] = TableCards.place(TableCards.fanCard(), Scene.opponentHandPose(p, i, info.handCount))
			end
			Plates.set(p, names[p] or "")
		end
		TableCards.hands[p] = fan
	end

	-- who each animal watches: the mover studies the table, everyone else watches the
	-- mover, and on your move they all watch you
	local function face(p: number): Vector3
		return (Scene.seatFrame(p) * CFrame.new(0, 2.2, Scene.ANIMAL_RADIUS)).Position
	end
	local winner = view.winner
	local lit: number? = nil
	for p = 1, Scene.seatCount do
		if playing and view.turn == p then
			Animals.lookAt(p, (Scene.yourFrame() * CFrame.new(0, 0.2, 0)).Position)
			lit = p
		elseif playing and view.turn ~= you then
			Animals.lookAt(p, face(view.turn))
		elseif view.phase == "over" and winner and winner ~= you then
			Animals.lookAt(p, face(winner))
		else
			Animals.lookAt(p, Seat.eye())
		end
	end
	if view.phase == "setup" then
		lit = you
	elseif view.phase == "over" then
		lit = winner
	end
	Seat.light(lit, TURN_LIGHT)
end

-- The opening deal: three face-down cards to every seat, then hands to the others.
-- (Your own hand slides out of the deck as real cards when it is set.) Yields.
function Table.deal(view: View)
	TableCards.clear()
	local deck = Scene.drawPose(DECK_SIZE)
	TableCards.placeDeck(Scene.deckHeight(DECK_SIZE), deck)
	local top = deck + Vector3.new(0, 1.4, 0)
	local seats = #view.players
	for slot = 1, 3 do
		for p = 1, seats do
			Motion.fly(TableCards.place(CardFactory.new(nil), top), Scene.slotPose(p, slot, false), 0.32, 1.6)
			task.wait(0.07)
		end
	end
	for _ = 1, 3 do
		for p = 1, seats do
			if p ~= Scene.you then
				Motion.flyAway(TableCards.place(TableCards.fanCard(), top), Scene.handCenter(p), 0.32, 1.2)
				task.wait(0.05)
			end
		end
	end
	task.wait(0.4)
end

----------------------------------------------------------------------
-- your hand
----------------------------------------------------------------------

-- cards: your hand, sorted so equal numbers are neighbours.
function Table.setHand(hand: { Card }, styles: { [number]: Hand.Style }, setup: boolean)
	Hand.set(hand, styles, setup, TableCards.deckTop())
end

-- What to point at, and what the plate over the pile says. Everything left out is not shown.
export type Pointers = {
	cards: { number }?, -- ids of cards of yours
	again: boolean?, -- those cards are pulled out already: a second tap plays them
	pile: boolean?,
	slots: { number }?, -- which of your face-down cards
	tag: string?,
}

-- Points arrows at the things to tap and labels the pile. Call after setHand, so cards
-- are pointed at where they now belong.
function Table.guide(pointers: Pointers)
	if not Scene.entered then
		return
	end
	local spots: { Guide.Spot } = {}
	for _, id in ipairs(pointers.cards or {}) do
		local place = Hand.placeOf(id)
		if place then
			table.insert(spots, { at = place, again = pointers.again })
		end
	end
	if pointers.pile then
		table.insert(spots, { at = Scene.pileTopPosition() })
	end
	for _, slot in ipairs(pointers.slots or {}) do
		table.insert(spots, { at = Scene.slotPose(Scene.you, slot, false).Position })
	end
	Guide.point(spots)
	Guide.tag(pointers.tag)
end

-- Shows you one of your own face-down cards for a while: a copy of it rises from its
-- place, face toward you, and is gone again. The card itself stays face down.
function Table.showPeek(slot: number, card: Card, seconds: number)
	if not Scene.entered then
		return
	end
	local rest = Scene.slotPose(Scene.you, slot, true)
	local part = CardFactory.new(card, true)
	part.CFrame = rest
	part.Parent = Scene.fxFolder
	local shown = CFrame.new(rest.Position + Vector3.new(0, PEEK_LIFT, 0))
		* Scene.yourFrame().Rotation
		* CFrame.Angles(PEEK_TILT, 0, 0)
		* CFrame.Angles(0, Scene.FACE_YAW, 0)
	TweenService:Create(part, PEEK_RISE, { CFrame = shown }):Play()
	task.delay(seconds, function()
		if part.Parent then
			local back = TweenService:Create(part, PEEK_RISE, { CFrame = rest })
			back.Completed:Once(function()
				part:Destroy()
			end)
			back:Play()
			task.delay(PEEK_RISE.Time + 0.5, function()
				part:Destroy() -- whether or not the tween finished
			end)
		end
	end)
end

function Table.shakeCard(cardId: number)
	Hand.shake(cardId)
end

-- Starts cards toward the pile the instant you commit, before the server answers.
function Table.anticipate(cardIds: { number })
	local next = #TableCards.pile + 1
	Hand.throwToward(cardIds, Scene.pilePose(next, next) + Vector3.new(0, ANTICIPATE_LIFT, 0))
end

----------------------------------------------------------------------
-- showing one thing that happened (each yields until its moment is over)
----------------------------------------------------------------------

-- Shows one event. Yields until its moment is over.
function Table.play(event: GameEvent)
	Playback.play(event)
end

-- Seat p's animal reacts (see Table/Emotes).
-- Shows which seats hold VIPs: their names are written in gold.
function Table.showVips(seats: { SeatInfo })
	if not Scene.entered then
		return
	end
	for p, seat in ipairs(seats) do
		Plates.gild(p, seat.vip == true)
	end
end

-- Every animal at the table except seat p reacts.
function Table.reactOthers(p: number, emote: Animals.Emote)
	if not Scene.entered then
		return
	end
	for seat = 1, Scene.seatCount do
		if seat ~= p then
			Animals.emote(seat, emote)
		end
	end
end

function Table.react(p: number, emote: Animals.Emote)
	if Scene.entered and p ~= Scene.you then
		Animals.emote(p, emote)
	end
end

function Table.shake(amount: number, seconds: number)
	Seat.shake(amount, seconds)
end

-- Fans the whole pile out for a moment so you can look through it.
function Table.spreadPile()
	local pile = TableCards.pile
	local total = #pile
	if total == 0 then
		return
	end
	for i, part in ipairs(pile) do
		local row = math.floor((i - 1) / SPREAD_PER_ROW)
		local column = (i - 1) % SPREAD_PER_ROW
		local inRow = math.min(SPREAD_PER_ROW, total - row * SPREAD_PER_ROW)
		local x = (column - (inRow - 1) / 2) * 1.45
		local pose = Scene.flat(Scene.yourFrame(), x, 0.6 + i * 0.012, -2.4 + row * 1.9, true, 0)
		TweenService:Create(part, SPREAD, { CFrame = pose }):Play()
	end
	task.delay(SPREAD_SECONDS, function()
		if TableCards.pile ~= pile then
			return -- the table has moved on
		end
		for i, part in ipairs(pile) do
			if part.Parent then
				TweenService:Create(part, SPREAD, { CFrame = Scene.pilePose(i, total) }):Play()
			end
		end
	end)
end

----------------------------------------------------------------------
-- taps and the pointer
----------------------------------------------------------------------

-- The deck, the pile or one of your face-down cards under a ray, if any.
local function tablePartOn(ray: Ray): BasePart?
	local folder = Scene.cardsFolder
	if not folder then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * TAP_REACH, params)
	return if hit and hit.Instance:IsA("BasePart") then hit.Instance else nil
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or not Scene.entered then
		return
	end
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
		return
	end
	local ray = camera:ScreenPointToRay(input.Position.X, input.Position.Y)
	if Table.choosingSlot then
		-- one of your three table stacks is being chosen: they come before the hand
		local slot = slotOn(ray)
		if slot and Table.onDownTapped then
			Table.onDownTapped(slot)
			return
		end
	end
	local cardId, where = Hand.cardAt(ray)
	if cardId and where then
		if Table.onCardTapped then
			Table.onCardTapped(cardId, where)
		end
		return
	end
	local part = tablePartOn(ray)
	local slot = part and part:GetAttribute("DownSlot") :: number?
	if slot then
		if Table.onDownTapped then
			Table.onDownTapped(slot)
		end
	elseif part and part:GetAttribute("Deck") then
		if Table.onDeckTapped then
			Table.onDeckTapped()
		end
	elseif part and part:GetAttribute("Pile") then
		if Table.onPileTapped then
			Table.onPileTapped()
		end
	elseif Table.onMissTapped then
		Table.onMissTapped()
	end
end)

UserInputService.InputChanged:Connect(function(input: InputObject)
	if not Scene.entered or input.UserInputType ~= Enum.UserInputType.MouseMovement then
		return
	end
	Seat.glance(input.Position.X / camera.ViewportSize.X * 2 - 1)
	local cardId = Hand.cardAt(camera:ScreenPointToRay(input.Position.X, input.Position.Y))
	Hand.hover(cardId)
end)

Effects.shake = Seat.shake

return Table
