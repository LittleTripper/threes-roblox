--!strict
--[[
	ThreesClient — the player's side of a table.

	Shows what the server sends, one state at a time so every move gets its
	moment, and turns taps into requests. It never decides anything about the
	game: the server owns the rules and this script only asks.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Rules = require(shared:WaitForChild("ThreesRules"))
local Types = require(shared:WaitForChild("Types"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local Link = require(script.Parent:WaitForChild("Link"))
local TableView = require(script.Parent:WaitForChild("Table"))
local TableOptions = require(script.Parent:WaitForChild("Table"):WaitForChild("TableOptions"))
local Words = require(script.Parent:WaitForChild("Words"))
local Perks = require(shared:WaitForChild("Perks"))
local PeekRemote = shared:WaitForChild("Remotes"):WaitForChild("Peek") :: RemoteEvent

type Card = Types.Card
type View = Types.View
type GameEvent = Types.GameEvent
type TableMeta = Types.TableMeta

local CONFIG = Rules.DEFAULT_CONFIG

local SETUP_LOCK_SECONDS = 1.6 -- after your third saved card, how long before it is sent
local PILE_DOUBLE_TAP_SECONDS = 0.45
local REDEAL_DELAY = 0.4 -- between clearing a finished game and asking for the next
local BURN_PAUSE = 1.1 -- lets a cleared pile finish blowing away
local TABLE_WAIT_SECONDS = 5
local COACH_NUDGE = "Try the move the coach describes."

local view: View? = nil
local names: { string } = {}
local perksOn = true -- perks may be used at this table (the table's choice before the deal)
local peeking = false -- you pressed PEEK and are choosing which face-down card to look at
local peeked = false -- you have had your peek this game
local render: () -> ()
local selected: { [number]: boolean } = {} -- card ids pulled out (play) or saved (setup)
local playsMade = 0
local setupToken = 0

----------------------------------------------------------------------
-- reading the view
----------------------------------------------------------------------

local function myHand(current: View): { Card }
	local you = current.you
	local me = you and current.players[you]
	return (me and me.hand) or {}
end

local function isMyTurn(current: View): boolean
	return current.phase == "play" and current.turn == current.you
end

local function isLegal(current: View, rank: number): boolean
	return table.find(current.legalRanks or {}, rank) ~= nil
end

local function selectedIds(current: View): { number }
	local ids: { number } = {}
	for _, card in ipairs(myHand(current)) do
		if selected[card.id] then
			table.insert(ids, card.id)
		end
	end
	return ids
end

----------------------------------------------------------------------
-- drawing the current state
----------------------------------------------------------------------

local function renderHand(current: View)
	local cards = table.clone(myHand(current))
	table.sort(cards, function(a: Card, b: Card): boolean
		local sa, sb = Rules.strength(CONFIG, a.rank), Rules.strength(CONFIG, b.rank)
		if sa ~= sb then
			return sa < sb
		end
		return a.id < b.id
	end)
	local myTurn = isMyTurn(current)
	local styles: { [number]: "normal" | "legal" | "selected" | "dim" } = {}
	for _, card in ipairs(cards) do
		if selected[card.id] then
			styles[card.id] = "selected"
		elseif Link.coach then
			-- a practice game lights only the cards its coach is talking about
			local lit = Link.wants(card.rank) and (myTurn or current.phase == "setup")
			styles[card.id] = if lit then "legal" else "dim"
		elseif myTurn then
			styles[card.id] = if isLegal(current, card.rank) then "legal" else "dim"
		else
			styles[card.id] = "normal"
		end
	end
	TableView.setHand(cards, styles, current.phase == "setup")
end

local function renderCaption(current: View)
	if Link.isLocal() and current.phase == "over" then
		Hud.setCaption("YOU WIN") -- a practice game ends with its coach, not with another deal
		return
	end
	Hud.setCaption(Words.caption(current, names, playsMade))
end

-- Offers the peek perk when there is one to use: perks on at this table, a real game in
-- play, a face-down card of yours on the table, and no peek made yet this game.
local function renderPeek(current: View)
	local me = current.players[current.you or 0]
	local hasDown = false
	for _, present in ipairs(if me then me.downs else {}) do
		hasDown = hasDown or present
	end
	local offered = perksOn and not Link.isLocal() and current.phase == "play" and hasDown and not peeked
	TableView.choosingSlot = offered and peeking
	if not offered then
		peeking = false
		TableOptions.offerPeek(nil, nil)
		return
	end
	local label = if peeking then "CANCEL" else ("PEEK · %d"):format(Perks.PEEK_PRICE)
	TableOptions.offerPeek(label, function()
		peeking = not peeking
		if peeking then
			Hud.note("Tap one of your face-down cards to look at it.")
		end
		render()
	end)
end

-- Arrows over what to tap, and the plate over the pile saying what its top card accepts.
-- A practice game points at exactly the move its coach describes; a real game points only
-- at the pile when taking it is the one thing you can do, and labels the pile while you
-- are new.
local function renderGuide(current: View)
	local myTurn = isMyTurn(current)
	local playing = current.phase == "play"
	local pointers: TableView.Pointers = {}
	local coach = Link.coach
	if coach then
		if myTurn or current.phase == "setup" then
			-- the cards the coach wants: first the ones still to pull out, then (all out) the same again
			local wanted: { number }, waiting: { number } = {}, {}
			for _, card in ipairs(myHand(current)) do
				if Link.wants(card.rank) then
					table.insert(wanted, card.id)
					if not selected[card.id] then
						table.insert(waiting, card.id)
					end
				end
			end
			local allOut = #waiting == 0 and current.phase ~= "setup"
			pointers.cards = if allOut then { wanted[1] } else waiting
			pointers.again = allOut
		end
		pointers.pile = myTurn and coach.pickup == true
		if myTurn and coach.flip and current.mustFlip then
			local me = current.players[current.you or 0]
			local slots: { number } = {}
			for slot, present in ipairs(if me then me.downs else {}) do
				if present then
					table.insert(slots, slot)
				end
			end
			pointers.slots = slots
		end
	elseif myTurn and playing then
		pointers.pile = current.canPickUp and not current.mustFlip and #(current.legalRanks or {}) == 0
	end
	if peeking then
		-- choosing a card to peek at: point at your face-down cards
		local me = current.players[current.you or 0]
		local slots: { number } = {}
		for slot, present in ipairs(if me then me.downs else {}) do
			if present then
				table.insert(slots, slot)
			end
		end
		pointers.slots = slots
	end
	local practising = Link.isLocal()
	local showTag = playing
		and not current.mustFlip
		and (practising or (myTurn and Words.isNew(playsMade)))
		and not pointers.pile
	pointers.tag = if showTag then Words.pileTag(current) else nil
	TableView.guide(pointers)
end

function render()
	local current = view
	if current then
		renderHand(current)
		renderCaption(current)
		renderPeek(current)
		renderGuide(current)
	end
end

----------------------------------------------------------------------
-- showing what just happened
----------------------------------------------------------------------

-- How many cards seat p still has to get rid of: hand, saved and face-down together.
local function cardsLeft(of: View, p: number): number
	local seat = of.players[p]
	if not seat then
		return 0
	end
	local left = seat.handCount + #seat.ups
	for _, present in ipairs(seat.downs) do
		if present then
			left += 1
		end
	end
	return left
end

-- When somebody comes down to their last card, the rest of the table notices.
local function noticeLastCards(before: View, after: View)
	if after.phase ~= "play" then
		return
	end
	for p = 1, #after.players do
		if cardsLeft(after, p) == 1 and cardsLeft(before, p) > 1 then
			TableView.reactOthers(p, "worry")
			local name = names[p]
			if p == after.you then
				Hud.note("You are down to your last card.")
			elseif name and name ~= "" then
				Hud.note(name .. " is down to one card.")
			end
		end
	end
end

-- Plays the events of one server update, in order. Yields while each one is shown.
local function playEvents(events: { GameEvent })
	for _, event in ipairs(events) do
		local who = event.player
		if event.type == "play" then
			TableView.play(event)
			if event.from == "down" then
				TableView.react(who, "happy")
			end
		elseif event.type == "burn" then
			TableView.react(who, "cheer")
			TableView.play(event)
			task.wait(BURN_PAUSE)
		elseif event.type == "flipFail" then
			TableView.play(event)
			TableView.react(who, "sad")
		elseif event.type == "pickup" then
			TableView.react(who, "sad")
			TableView.play(event)
			if #(event.cards or {}) >= 6 then
				TableView.shake(0.4, 0.3)
			end
		elseif event.type == "takeUps" then
			TableView.play(event)
		elseif event.type == "draw" or event.type == "win" or event.type == "reveal" then
			TableView.play(event)
		end
		-- the lesson comes after the move it explains has been seen
		local key, lesson = Words.lesson(event)
		if key and lesson and not Link.isLocal() then -- a practice game has its own coach
			Hud.teach(key, lesson)
		end
	end
end

local function showWaiting(meta: TableMeta)
	view = nil
	selected = {}
	local seats = meta.seats or {}
	local mine = seats[meta.seat or 0]
	local others = 0
	for p, seat in ipairs(seats) do
		if p ~= meta.seat and not seat.empty then
			others += 1
		end
	end
	local houseFills = meta.houseFills ~= false
	perksOn = meta.perks ~= false
	peeking, peeked = false, false
	TableOptions.show(houseFills, perksOn, function(wanted: boolean)
		Link.send("house", wanted)
	end, function(wanted: boolean)
		Link.send("perks", wanted)
	end)
	if not houseFills and others == 0 then
		Hud.setCaption("FRIENDS ONLY", "The deal needs one more player.")
	elseif mine and mine.ready then
		Hud.setCaption("WAITING", "Dealing as soon as everyone taps, or in a moment.")
	elseif others > 0 then
		Hud.setCaption("TAP THE DECK TO DEAL", "The game starts when everyone has tapped.")
	else
		Hud.setCaption("TAP THE DECK TO DEAL", "The house plays the empty seats.")
	end
	TableView.showWaiting(seats)
end

----------------------------------------------------------------------
-- one server update at a time
----------------------------------------------------------------------

type Update = { view: View?, events: { GameEvent }, names: { string }?, meta: TableMeta? }

local queue: { Update } = {}
local busy = false

local function show(update: Update)
	local meta = update.meta
	if not meta or meta.left or not meta.tableName or not meta.seat then
		TableView.leave()
		view = nil
		Hud.setVisible(false)
		TableOptions.hide()
		TableOptions.offerPeek(nil, nil)
		return
	end
	local model = workspace:WaitForChild(meta.tableName, TABLE_WAIT_SECONDS)
	if not model then
		return
	end
	if not TableView.isAt(model, meta.seat) then
		TableView.enter(model, meta.seat)
		view = nil
	end
	Hud.setVisible(true)
	names = update.names or names
	TableView.showVips(meta.seats or {})

	local newView = update.view
	if not newView then
		showWaiting(meta)
		return
	end
	TableOptions.hide() -- the choice is made once the cards are out
	perksOn = meta.perks ~= false
	local previous = view
	if previous and #update.events > 0 then
		local ok, problem = pcall(function()
			playEvents(update.events)
		end)
		if not ok then
			warn("Threes: could not show a move: " .. tostring(problem))
		end
		noticeLastCards(previous, newView)
	end
	if newView.phase == "setup" and (not previous or previous.phase ~= "setup") then
		TableView.deal(newView)
		peeking, peeked = false, false -- a new game, a new peek
	end
	view = newView
	selected = {}
	render()
	TableView.sync(newView, names)
end

local function processQueue()
	if busy then
		return
	end
	busy = true
	while #queue > 0 do
		show(table.remove(queue, 1) :: Update)
	end
	busy = false
end

Link.onState(function(newView: View?, events: { GameEvent }?, newNames: { string }?, meta: TableMeta?)
	table.insert(queue, { view = newView, events = events or {}, names = newNames, meta = meta })
	task.spawn(processQueue)
end)

-- The server showing you the face-down card you paid to look at.
PeekRemote.OnClientEvent:Connect(function(slot: unknown, card: unknown)
	if typeof(slot) == "number" and typeof(card) == "table" then
		peeked = true
		TableView.showPeek(slot, card :: Card, Perks.PEEK_SECONDS)
		render()
	end
end)

-- A refused action: put the table back the way the server says it is.
Link.onRejected(function(reason: string)
	if reason == "NeedTwoPlayers" then
		return -- the caption already says so; there is no game to redraw
	elseif reason == "Coach" then
		Hud.note(COACH_NUDGE) -- a practice game wanted a different move
	elseif reason == "NoChips" then
		Hud.note(("A peek costs %d chips."):format(Perks.PEEK_PRICE))
	elseif reason == "PeekUsed" then
		peeked = true
		Hud.note("You have used your peek this game.")
	end
	selected = {}
	render()
end)

----------------------------------------------------------------------
-- taps
----------------------------------------------------------------------

-- Setup: tap a card to move it to your saved row, tap it again to take it back.
-- Once three are chosen they are sent after a short pause, in case you change your mind.
local function toggleSaved(current: View, card: Card)
	local you = current.you
	local me = you and current.players[you]
	if not me or me.upsChosen then
		return
	end
	if selected[card.id] then
		selected[card.id] = nil
	elseif #selectedIds(current) < CONFIG.upCount then
		selected[card.id] = true
	else
		TableView.shakeCard(card.id)
	end
	render()
	setupToken += 1
	local token = setupToken
	if #selectedIds(current) == CONFIG.upCount then
		task.delay(SETUP_LOCK_SECONDS, function()
			local latest = view
			if
				setupToken == token
				and latest
				and latest.phase == "setup"
				and #selectedIds(latest) == CONFIG.upCount
			then
				Link.send("chooseUps", selectedIds(latest))
			end
		end)
	end
end

-- Play: pulls one card out of its stack, ready to play. Cards of another number go back.
local function pull(current: View, card: Card)
	for _, other in ipairs(myHand(current)) do
		if selected[other.id] and other.rank ~= card.rank then
			selected[other.id] = nil
		end
	end
	selected[card.id] = true
	render()
end

-- Plays every pulled-out card. They always share one number.
local function playPulled(current: View)
	local ids = selectedIds(current)
	if #ids == 0 then
		return
	end
	local rank = 0
	for _, card in ipairs(myHand(current)) do
		if card.id == ids[1] then
			rank = card.rank
		end
	end
	if not (isMyTurn(current) and isLegal(current, rank)) then
		for _, id in ipairs(ids) do
			TableView.shakeCard(id)
		end
		-- say why, every time: a wiggle alone leaves a new player guessing
		Hud.note(if isMyTurn(current) then Words.pileNeeds(current) else "Wait for your turn.")
		return
	end
	playsMade += 1
	selected = {}
	TableView.anticipate(ids) -- the cards leave at once; the server's answer catches up
	Link.send("play", ids)
end

-- No timing anywhere in the hand: tap a stack to pull a card out, tap a pulled-out card
-- (or a stack with nothing left to pull) to play.
TableView.onCardTapped = function(cardId: number, where: string)
	local current = view
	if not current then
		return
	end
	local card: Card? = nil
	for _, candidate in ipairs(myHand(current)) do
		if candidate.id == cardId then
			card = candidate
		end
	end
	if not card then
		return
	end
	if not Link.wants(card.rank) and not selected[card.id] then
		TableView.shakeCard(card.id)
		Hud.note(COACH_NUDGE)
		return
	end
	if current.phase == "setup" then
		toggleSaved(current, card)
	elseif current.phase == "play" then
		if where == "hand" then
			pull(current, card)
		else
			playPulled(current)
		end
	end
end

-- A tap on bare felt puts pulled-out cards back.
TableView.onMissTapped = function()
	local current = view
	if current and current.phase == "play" and next(selected) then
		selected = {}
		render()
	end
end

TableView.onDownTapped = function(slot: number)
	local current = view
	if current and peeking then
		peeking = false
		Link.send("peek", slot)
		render()
	elseif current and isMyTurn(current) and current.mustFlip then
		Link.send("flip", slot)
	end
end

-- The deck deals you in, and deals again after a game.
TableView.onDeckTapped = function()
	local current = view
	if not current then
		Hud.setCaption("DEALING")
		Link.send("ready")
	elseif current.phase == "over" then
		Link.send("newGame")
		task.delay(REDEAL_DELAY, function()
			Link.send("ready")
		end)
	end
end

-- One tap fans the pile out to look through it; a second quick tap takes it.
local pileTapToken = 0
local pileTapPending = false
TableView.onPileTapped = function()
	local current = view
	if not current or current.phase ~= "play" then
		return
	end
	-- With nothing to play, taking the pile is the only move: one tap does it. (Taking it
	-- when you could have played is rare and on purpose, so that still needs two.)
	local stuck = isMyTurn(current) and current.canPickUp and not current.mustFlip and #(current.legalRanks or {}) == 0
	local coached = Link.coach
	if stuck and (not coached or coached.pickup) then
		pileTapPending = false
		Link.send("pickup")
		return
	end
	pileTapToken += 1
	local token = pileTapToken
	if pileTapPending then
		pileTapPending = false
		local coach = Link.coach
		if coach and not coach.pickup then
			Hud.note(COACH_NUDGE)
		elseif isMyTurn(current) and current.canPickUp then
			Link.send("pickup")
		end
		return
	end
	pileTapPending = true
	task.delay(PILE_DOUBLE_TAP_SECONDS, function()
		if pileTapPending and pileTapToken == token then
			pileTapPending = false
			TableView.spreadPile()
		end
	end)
end

Hud.onLeave = function()
	Link.send("leave")
end

Link.send("sync")
