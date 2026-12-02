--!strict
--[[
	Playback — shows one thing that happened at the table: a card thrown on the
	pile, the pile cleared, a blind flip, a pick-up, a win, the cards turned up after
	it. Each yields until its
	moment is over, so moments play one after another in the order they happened.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Looks = require(shared:WaitForChild("Looks"))
local Types = require(shared:WaitForChild("Types"))

local Animals = require(script.Parent.Animals)
local CardFactory = require(script.Parent.CardFactory)
local Effects = require(script.Parent.Effects)
local Hand = require(script.Parent.Hand)
local Motion = require(script.Parent.Motion)
local Scene = require(script.Parent.Scene)
local Seat = require(script.Parent.Seat)
local TableCards = require(script.Parent.TableCards)

type GameEvent = Types.GameEvent

local Playback = {}

local function takeDown(p: number, slot: number): CFrame
	local row = TableCards.downs[p]
	local old = row and row[slot]
	if old then
		local pose = old.CFrame
		old:Destroy()
		row[slot] = nil
		return pose
	end
	return Scene.slotPose(p, slot, false)
end

local BIG_PILE = 5 -- cards: taking this many or more is worth a chuckle from the others

-- Every animal at the table but seat `p` reacts. (The seat itself is told by the client
-- script, which knows whose move it was.)
local function others(p: number, emote: Animals.Emote)
	for seat = 1, Scene.seatCount do
		if seat ~= p then
			Animals.emote(seat, emote)
		end
	end
end

local function showPlay(event: GameEvent)
	local p = event.player
	if event.from == "down" then
		others(p, "lean") -- a blind card: everyone wants to see it
	end
	for _, card in ipairs(event.cards or {}) do
		local from: CFrame
		if event.from == "down" then
			from = takeDown(p, event.slot or 1)
		elseif p == Scene.you then
			from = Hand.remove(card.id) or Scene.handCenter(p)
		else
			local fan = TableCards.hands[p]
			local held = fan and table.remove(fan)
			from = if held then held.CFrame else Scene.handCenter(p)
			if held then
				held:Destroy()
			end
		end
		local part = TableCards.placeOnPile(card, from)
		TableCards.settlePile()
		Effects.cardSound()
		Motion.fly(part, Scene.pilePose(#TableCards.pile, #TableCards.pile), 0.45, 2.4, function()
			Seat.shake(0.06, 0.1)
		end, Motion.throwSpin())
		Animals.gesture(p)
		task.wait(0.17)
	end
	task.wait(0.4)
end

local function showBurn(event: GameEvent)
	Effects.cue("clear")
	if event.reason == "fourOfAKind" then
		others(event.player, "gasp")
	end
	local target = Scene.pileTopPosition()
	if event.reason == "ten" then
		Effects.lightning(target)
	else
		Effects.shockwave(target, CardFactory.GOLD)
	end
	Effects.blowAway(TableCards.pile)
	TableCards.pile = {}
end

-- A blind card that was too low: held up for everyone to see, then dropped on the pile.
local function showFlipFail(event: GameEvent)
	local card = event.card
	if not card then
		return
	end
	local part = TableCards.place(CardFactory.new(card), takeDown(event.player, event.slot or 1))
	Animals.gesture(event.player)
	others(event.player, "lean")
	local held = CFrame.lookAt(Scene.pileTopPosition() + Vector3.new(0, 3.2, 0), Seat.eye())
		* CFrame.Angles(math.rad(-90), 0, 0)
		* CFrame.Angles(0, math.pi / 2, 0)
	Motion.fly(part, held, 0.45, 1)
	task.wait(1.1)
	part.CanQuery = true
	part:SetAttribute("Pile", true)
	table.insert(TableCards.pile, part)
	Motion.fly(part, Scene.pilePose(#TableCards.pile, #TableCards.pile), 0.3, 0)
	task.wait(0.35)
end

local function showPickup(event: GameEvent)
	local p = event.player
	if #TableCards.pile >= BIG_PILE then
		others(p, "giggle")
	end
	if p == Scene.you then
		-- your real cards lift straight off the pile when your hand is next set
		Hand.liftOffFrom(Scene.flat(Scene.yourFrame(), 0.4, 0.3, -0.3, true, 0))
		for _, part in ipairs(TableCards.pile) do
			part:Destroy()
		end
		TableCards.pile = {}
		return
	end
	local target = Scene.handCenter(p)
	for _, part in ipairs(TableCards.pile) do
		Motion.flyAway(part, target, 0.42, 2)
		task.wait(0.035)
	end
	TableCards.pile = {}
	task.wait(0.45)
end

local function showDraw(event: GameEvent)
	local p = event.player
	if p == Scene.you then
		return -- your own new cards slide out of the deck as themselves
	end
	local count = if event.cards then #event.cards else (event.count or 0)
	for _ = 1, count do
		Motion.flyAway(TableCards.place(TableCards.fanCard(), TableCards.deckTop()), Scene.handCenter(p), 0.35, 1.4)
		task.wait(0.1)
	end
	task.wait(0.25)
end

local function showTakeUps(event: GameEvent)
	local p = event.player
	local row: { [number]: BasePart } = TableCards.ups[p] or {}
	TableCards.ups[p] = {}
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

local SWEEP_SECONDS = 0.4
local CHEER_SECONDS = 1.1 -- the winner's moment, before the table is tidied

-- The game is over: everything still lying about slides back to the deck, so the table is
-- clear for the face-down cards to be turned up (and has far fewer cards on it meanwhile).
local function sweepTable()
	local home = TableCards.deckTop()
	local function sweep(part: BasePart)
		Motion.flyAway(part, home, SWEEP_SECONDS, 0.8)
	end
	for _, part in ipairs(TableCards.pile) do
		sweep(part)
	end
	TableCards.pile = {}
	for p = 1, Scene.seatCount do
		local ups, fan = TableCards.ups[p], TableCards.hands[p]
		if ups then
			for _, part in ups do
				sweep(part)
			end
		end
		if fan then
			for _, part in ipairs(fan) do
				sweep(part)
			end
		end
		TableCards.ups[p], TableCards.hands[p] = {}, {}
	end
	Effects.cue("clear")
	task.wait(SWEEP_SECONDS + 0.15)
end

-- A face-down card nobody got to play, turned up where it lies.
local function showReveal(event: GameEvent)
	local card, slot = event.card, event.slot
	if not card or not slot then
		return
	end
	local p = event.player
	local part = TableCards.place(CardFactory.new(card), takeDown(p, slot))
	local row = TableCards.downs[p] or {}
	row[slot] = part
	TableCards.downs[p] = row
	Effects.cardSound()
	Motion.fly(part, Scene.slotPose(p, slot, true), 0.38, 1.1)
	task.wait(0.24)
end

local function showWin(event: GameEvent)
	Effects.cue("win")
	Effects.shockwave(Scene.pileTopPosition(), CardFactory.GOLD)
	-- the winner's own win moment, if they wear one (the server names it on the table)
	local tableModel, effects = Scene.tableModel, Scene.fxFolder
	local moment = tableModel and tableModel:GetAttribute("WinMoment")
	if effects and typeof(moment) == "string" then
		Looks.celebrate(effects, Scene.pileTopPosition() + Vector3.new(0, 2, 0), moment)
	end
	for seat = 1, Scene.seatCount do
		Animals.emote(seat, if seat == event.player then "cheer" else "shake")
	end
	task.wait(CHEER_SECONDS)
	sweepTable()
end

local SHOW: { [string]: (GameEvent) -> () } = {
	play = showPlay,
	burn = showBurn,
	flipFail = showFlipFail,
	pickup = showPickup,
	draw = showDraw,
	takeUps = showTakeUps,
	win = showWin,
	reveal = showReveal,
}

-- Shows one event. Yields until its moment is over.
function Playback.play(event: GameEvent)
	local show = SHOW[event.type]
	if show then
		show(event)
	end
end

return Playback
