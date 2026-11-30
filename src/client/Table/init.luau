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
local Layout = require(shared:WaitForChild("TableLayout"))
local Looks = require(shared:WaitForChild("Looks"))
local Types = require(shared:WaitForChild("Types"))

local Animals = require(script.Animals)
local CardFactory = require(script.CardFactory)
local Effects = require(script.Effects)
local Hand = require(script.Hand)
local Motion = require(script.Motion)
local Plates = require(script.Plates)
local Scene = require(script.Scene)
local Seat = require(script.Seat)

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
local OPPONENT_CARD_THICKNESS = 0.03
local TURN_LIGHT = 5.5
local WAITING_LIGHT = 4.5
local TAP_REACH = 60 -- studs a tap is traced into the scene
local ANTICIPATE_LIFT = 0.9 -- how far above the pile a committed card heads before the server answers
local SPREAD_PER_ROW = 8 -- looking through the pile: cards per row,
local SPREAD_SECONDS = 2.6 -- and how long it stays fanned out
local SPREAD = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SETTLE = TweenInfo.new(0.2)

local Table = {}

-- Taps, reported to whoever owns the game state. `where` says what in the hand was hit:
-- "hand" a stack with a card to pull, "staged" a pulled-out card, "spent" a stack with
-- nothing left to pull, "slot" a card in your saved row during setup.
Table.onCardTapped = nil :: ((cardId: number, where: Hand.Hit) -> ())?
Table.onDownTapped = nil :: ((slot: number) -> ())?
Table.onDeckTapped = nil :: (() -> ())?
Table.onPileTapped = nil :: (() -> ())?
Table.onMissTapped = nil :: (() -> ())? -- a tap that hit nothing

-- Every card on the table that is not in your hand.
type TableCards = {
	pile: { BasePart },
	draw: BasePart?,
	ups: { [number]: { [number]: BasePart } },
	downs: { [number]: { [number]: BasePart } },
	hands: { [number]: { BasePart } }, -- the fans the other seats hold
}

local function noCards(): TableCards
	return { pile = {}, draw = nil, ups = {}, downs = {}, hands = {} }
end

local cards = noCards()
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

local function clearTable()
	local folder = Scene.cardsFolder
	if folder then
		folder:ClearAllChildren()
	end
	cards = noCards()
end

local function place(part: BasePart, pose: CFrame): BasePart
	part.CFrame = pose
	part.Parent = Scene.cardsFolder
	return part
end

-- The draw stack: one block as tall as `height`, tappable.
local function placeDeck(height: number, pose: CFrame): BasePart
	local stack = CardFactory.new(nil)
	stack.Size = Vector3.new(Layout.CARD_SIZE.X, height, Layout.CARD_SIZE.Z)
	stack.CanQuery = true
	stack:SetAttribute("Deck", true)
	cards.draw = place(stack, pose)
	return stack
end

local function placeOnPile(card: Card, pose: CFrame): BasePart
	local part = CardFactory.new(card)
	part.CanQuery = true
	part:SetAttribute("Pile", true)
	table.insert(cards.pile, part)
	return place(part, pose)
end

-- A card back the size opponents hold.
local function fanCard(): BasePart
	local part = CardFactory.new(nil)
	CardFactory.resize(part, Scene.OPPONENT_CARD_SCALE, OPPONENT_CARD_THICKNESS)
	return part
end

-- Where a card leaves the deck from.
local function deckTop(): CFrame
	local draw = cards.draw
	if draw then
		return draw.CFrame + Vector3.new(0, draw.Size.Y / 2 + 0.5, 0)
	end
	return Scene.drawPose(1) + Vector3.new(0, 0.8, 0)
end

local function settlePile()
	local total = #cards.pile
	for i, part in ipairs(cards.pile) do
		if i < total then
			TweenService:Create(part, SETTLE, { CFrame = Scene.pilePose(i, total) }):Play()
		end
	end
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
	clearTable()
	local fx = Scene.fxFolder
	if fx then
		fx:ClearAllChildren()
	end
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
	end)
end

----------------------------------------------------------------------
-- showing a state
----------------------------------------------------------------------

-- Before a game: an empty table, a deck waiting to be tapped, and who is sitting where.
function Table.showWaiting(seats: { SeatInfo })
	Hand.clear()
	clearTable()
	local stack = placeDeck(WAITING_DECK_HEIGHT, Scene.flat(Scene.yourFrame(), 0, WAITING_DECK_HEIGHT / 2, 0, false, 0))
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
	clearTable()

	if view.drawCount > 0 then
		placeDeck(Scene.deckHeight(view.drawCount), Scene.drawPose(view.drawCount))
	end
	for i, card in ipairs(view.pile) do
		placeOnPile(card, Scene.pilePose(i, #view.pile))
	end

	-- nothing you can play: the pile itself asks to be taken
	local stuck = playing and view.turn == you and view.canPickUp and #(view.legalRanks or {}) == 0
	local topOfPile = cards.pile[#cards.pile]
	if stuck and topOfPile then
		CardFactory.pulse(topOfPile, CardFactory.ORANGE)
	end
	-- game over: the deck glows; tap it to deal again
	if view.phase == "over" then
		local deck = cards.draw or placeDeck(Scene.deckHeight(DECK_SIZE), Scene.drawPose(DECK_SIZE))
		CardFactory.pulse(deck, CardFactory.GOLD)
	end

	for p, info in ipairs(view.players) do
		local downs: { [number]: BasePart } = {}
		for slot, present in ipairs(info.downs) do
			if present then
				local part = place(CardFactory.new(nil), Scene.slotPose(p, slot, false))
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
		cards.downs[p] = downs

		local ups: { [number]: BasePart } = {}
		for slot, card in ipairs(info.ups) do
			ups[slot] = place(CardFactory.new(card), Scene.slotPose(p, slot, true))
		end
		cards.ups[p] = ups

		local fan: { BasePart } = {}
		if p ~= you then
			for i = 1, math.min(info.handCount, OPPONENT_FAN_MAX) do
				fan[i] = place(fanCard(), Scene.opponentHandPose(p, i, info.handCount))
			end
			Plates.set(p, names[p] or "")
		end
		cards.hands[p] = fan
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
	clearTable()
	local deck = Scene.drawPose(DECK_SIZE)
	placeDeck(Scene.deckHeight(DECK_SIZE), deck)
	local top = deck + Vector3.new(0, 1.4, 0)
	local seats = #view.players
	for slot = 1, 3 do
		for p = 1, seats do
			Motion.fly(place(CardFactory.new(nil), top), Scene.slotPose(p, slot, false), 0.32, 1.6)
			task.wait(0.07)
		end
	end
	for _ = 1, 3 do
		for p = 1, seats do
			if p ~= Scene.you then
				Motion.flyAway(place(fanCard(), top), Scene.handCenter(p), 0.32, 1.2)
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
	Hand.set(hand, styles, setup, deckTop())
end

function Table.shakeCard(cardId: number)
	Hand.shake(cardId)
end

-- Starts cards toward the pile the instant you commit, before the server answers.
function Table.anticipate(cardIds: { number })
	local next = #cards.pile + 1
	Hand.throwToward(cardIds, Scene.pilePose(next, next) + Vector3.new(0, ANTICIPATE_LIFT, 0))
end

----------------------------------------------------------------------
-- showing one thing that happened (each yields until its moment is over)
----------------------------------------------------------------------

local function takeDown(p: number, slot: number): CFrame
	local row = cards.downs[p]
	local old = row and row[slot]
	if old then
		local pose = old.CFrame
		old:Destroy()
		row[slot] = nil
		return pose
	end
	return Scene.slotPose(p, slot, false)
end

local function showPlay(event: GameEvent)
	local p = event.player
	for _, card in ipairs(event.cards or {}) do
		local from: CFrame
		if event.from == "down" then
			from = takeDown(p, event.slot or 1)
		elseif p == Scene.you then
			from = Hand.remove(card.id) or Scene.handCenter(p)
		else
			local fan = cards.hands[p]
			local held = fan and table.remove(fan)
			from = if held then held.CFrame else Scene.handCenter(p)
			if held then
				held:Destroy()
			end
		end
		local part = placeOnPile(card, from)
		settlePile()
		Effects.cardSound()
		Motion.fly(part, Scene.pilePose(#cards.pile, #cards.pile), 0.45, 2.4, function()
			Seat.shake(0.06, 0.1)
		end, Motion.throwSpin())
		Animals.gesture(p)
		task.wait(0.17)
	end
	task.wait(0.4)
end

local function showBurn(event: GameEvent)
	local target = Scene.pileTopPosition()
	if event.reason == "ten" then
		Effects.lightning(target)
	else
		Effects.shockwave(target, CardFactory.GOLD)
	end
	Effects.blowAway(cards.pile)
	cards.pile = {}
end

-- A blind card that was too low: held up for everyone to see, then dropped on the pile.
local function showFlipFail(event: GameEvent)
	local card = event.card
	if not card then
		return
	end
	local part = place(CardFactory.new(card), takeDown(event.player, event.slot or 1))
	Animals.gesture(event.player)
	local held = CFrame.lookAt(Scene.pileTopPosition() + Vector3.new(0, 3.2, 0), Seat.eye())
		* CFrame.Angles(math.rad(-90), 0, 0)
		* CFrame.Angles(0, math.pi / 2, 0)
	Motion.fly(part, held, 0.45, 1)
	task.wait(1.1)
	part.CanQuery = true
	part:SetAttribute("Pile", true)
	table.insert(cards.pile, part)
	Motion.fly(part, Scene.pilePose(#cards.pile, #cards.pile), 0.3, 0)
	task.wait(0.35)
end

local function showPickup(event: GameEvent)
	local p = event.player
	if p == Scene.you then
		-- your real cards lift straight off the pile when your hand is next set
		Hand.liftOffFrom(Scene.flat(Scene.yourFrame(), 0.4, 0.3, -0.3, true, 0))
		for _, part in ipairs(cards.pile) do
			part:Destroy()
		end
		cards.pile = {}
		return
	end
	local target = Scene.handCenter(p)
	for _, part in ipairs(cards.pile) do
		Motion.flyAway(part, target, 0.42, 2)
		task.wait(0.035)
	end
	cards.pile = {}
	task.wait(0.45)
end

local function showDraw(event: GameEvent)
	local p = event.player
	if p == Scene.you then
		return -- your own new cards slide out of the deck as themselves
	end
	local count = if event.cards then #event.cards else (event.count or 0)
	for _ = 1, count do
		Motion.flyAway(place(fanCard(), deckTop()), Scene.handCenter(p), 0.35, 1.4)
		task.wait(0.1)
	end
	task.wait(0.25)
end

local function showTakeUps(event: GameEvent)
	local p = event.player
	local row: { [number]: BasePart } = cards.ups[p] or {}
	cards.ups[p] = {}
	if p == Scene.you then
		Hand.liftOffFrom(Scene.slotPose(p, 2, true))
		for _, part in row do
			part:Destroy()
		end
		return
	end
	for _, part in row do
		Motion.flyAway(part, Scene.handCenter(p), 0.4, 1.5)
		task.wait(0.08)
	end
	task.wait(0.4)
end

local function showWin(event: GameEvent)
	Effects.shockwave(Scene.pileTopPosition(), CardFactory.GOLD)
	-- the winner's own win moment, if they wear one (the server names it on the table)
	local tableModel, effects = Scene.tableModel, Scene.fxFolder
	local moment = tableModel and tableModel:GetAttribute("WinMoment")
	if effects and typeof(moment) == "string" then
		Looks.celebrate(effects, Scene.pileTopPosition() + Vector3.new(0, 2, 0), moment)
	end
	for seat = 1, Scene.seatCount do
		Animals.emote(seat, if seat == event.player then "happy" else "sad")
	end
end

local SHOW: { [string]: (GameEvent) -> () } = {
	play = showPlay,
	burn = showBurn,
	flipFail = showFlipFail,
	pickup = showPickup,
	draw = showDraw,
	takeUps = showTakeUps,
	win = showWin,
}

-- Shows one event. Yields until its moment is over.
function Table.play(event: GameEvent)
	local show = SHOW[event.type]
	if show then
		show(event)
	end
end

-- Seat p's animal reacts: "happy" hops, "sad" slumps.
function Table.react(p: number, mood: Animals.Mood)
	if Scene.entered and p ~= Scene.you then
		Animals.emote(p, mood)
	end
end

function Table.shake(amount: number, seconds: number)
	Seat.shake(amount, seconds)
end

-- Fans the whole pile out for a moment so you can look through it.
function Table.spreadPile()
	local pile = cards.pile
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
		if cards.pile ~= pile then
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
