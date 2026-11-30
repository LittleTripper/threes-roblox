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
local TableView = require(script.Parent:WaitForChild("Table"))

type Card = Types.Card
type View = Types.View
type GameEvent = Types.GameEvent
type TableMeta = Types.TableMeta

local remotes = shared:WaitForChild("Remotes")
local Action = remotes:WaitForChild("Action") :: RemoteEvent
local State = remotes:WaitForChild("State") :: RemoteEvent
local Rejected = remotes:WaitForChild("Rejected") :: RemoteEvent

local CONFIG = Rules.DEFAULT_CONFIG

local SETUP_LOCK_SECONDS = 1.6 -- after your third saved card, how long before it is sent
local PILE_DOUBLE_TAP_SECONDS = 0.45
local REDEAL_DELAY = 0.4 -- between clearing a finished game and asking for the next
local BURN_PAUSE = 1.1 -- lets a cleared pile finish blowing away
local TIPS_FOR_PLAYS = 8 -- how many of your plays still get a tip about what the pile needs
local CONTROL_TIP_PLAYS = 2 -- and how many get the tip about how to play at all
local TABLE_WAIT_SECONDS = 5

local view: View? = nil
local names: { string } = {}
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

-- What the pile will accept, in a few lower-case words.
local function pileNeeds(current: View): string
	if current.openingRank then
		return "start with a " .. Rules.RANK_NAMES[current.openingRank]
	end
	local top = current.pileTop[#current.pileTop]
	if not top or top.rank == CONFIG.resetRank then
		return "play anything"
	elseif top.rank == CONFIG.lowRank then
		return "play a " .. Rules.RANK_NAMES[CONFIG.lowRank] .. " or lower"
	end
	return Rules.RANK_NAMES[top.rank] .. " or higher"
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
		elseif myTurn then
			styles[card.id] = if isLegal(current, card.rank) then "legal" else "dim"
		else
			styles[card.id] = "normal"
		end
	end
	TableView.setHand(cards, styles, current.phase == "setup")
end

local function renderCaption(current: View)
	local you = current.you
	local me = you and current.players[you]
	if current.phase == "setup" then
		if me and me.upsChosen then
			Hud.setCaption("WAIT")
		else
			Hud.setCaption("PICK 3 TO SAVE", "tap a card to move it up")
		end
	elseif current.phase == "play" then
		if not isMyTurn(current) then
			Hud.setCaption("WAIT")
		elseif current.mustFlip then
			Hud.setCaption("YOUR TURN", "tap a face-down card")
		elseif #(current.legalRanks or {}) == 0 then
			Hud.setCaption("TAKE THE PILE", "double tap the pile")
		elseif playsMade < CONTROL_TIP_PLAYS then
			Hud.setCaption("YOUR TURN", "tap a card to pull it out, tap it again to play")
		else
			-- the 7 rule is always spelled out because it runs backwards
			local top = current.pileTop[#current.pileTop]
			local afterSeven = top ~= nil and top.rank == CONFIG.lowRank
			Hud.setCaption("YOUR TURN", if afterSeven or playsMade < TIPS_FOR_PLAYS then pileNeeds(current) else nil)
		end
	else
		local winner = current.winner
		local title = if winner == you then "YOU WIN" else string.upper(names[winner or 0] or "") .. " WINS"
		Hud.setCaption(title, "tap the deck to play again")
	end
end

local function render()
	local current = view
	if current then
		renderHand(current)
		renderCaption(current)
	end
end

----------------------------------------------------------------------
-- showing what just happened
----------------------------------------------------------------------

-- Plays the events of one server update, in order. Yields while each one is shown.
local function playEvents(events: { GameEvent })
	for _, event in ipairs(events) do
		local who = event.player
		if event.type == "play" then
			TableView.play(event)
			local cards = event.cards or {}
			local rank = cards[1] and cards[1].rank
			if event.from == "down" then
				TableView.react(who, "happy")
			end
			if rank == CONFIG.burnRank then
				Hud.teach("ten", "a 10 clears the pile and that player goes again")
			elseif rank == CONFIG.resetRank then
				Hud.teach("two", "a 2 goes on anything")
			elseif rank == CONFIG.lowRank then
				Hud.teach("seven", "after a 7 the next card must be 7 or lower")
			elseif #cards >= 2 then
				Hud.teach("multi", "same number? tap the stack again to pull out another")
			end
		elseif event.type == "burn" then
			if event.reason == "fourOfAKind" then
				Hud.teach("four", "four of a kind clears the pile too")
			end
			TableView.react(who, "happy")
			TableView.play(event)
			task.wait(BURN_PAUSE)
		elseif event.type == "flipFail" then
			TableView.play(event)
			Hud.teach("flip", "face-down cards are a gamble: too low and you take the pile")
			TableView.react(who, "sad")
		elseif event.type == "pickup" then
			Hud.teach("pickup", "nothing to play means taking the whole pile")
			TableView.react(who, "sad")
			TableView.play(event)
			if #(event.cards or {}) >= 6 then
				TableView.shake(0.4, 0.3)
			end
		elseif event.type == "takeUps" then
			Hud.teach("ups", "hand and deck empty: the saved cards come next, then the face-down ones")
			TableView.play(event)
		elseif event.type == "draw" or event.type == "win" then
			TableView.play(event)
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
	if mine and mine.ready then
		Hud.setCaption("WAITING", "dealing as soon as everyone taps, or in a moment")
	elseif others > 0 then
		Hud.setCaption("TAP THE DECK TO DEAL", "the game starts when everyone has tapped")
	else
		Hud.setCaption("TAP THE DECK TO DEAL", "empty seats are filled by the house")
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

	local newView = update.view
	if not newView then
		showWaiting(meta)
		return
	end
	local previous = view
	if previous and #update.events > 0 then
		local ok, problem = pcall(function()
			playEvents(update.events)
		end)
		if not ok then
			warn("Threes: could not show a move: " .. tostring(problem))
		end
	end
	if newView.phase == "setup" and (not previous or previous.phase ~= "setup") then
		TableView.deal(newView)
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

State.OnClientEvent:Connect(function(newView: View?, events: { GameEvent }?, newNames: { string }?, meta: TableMeta?)
	table.insert(queue, { view = newView, events = events or {}, names = newNames, meta = meta })
	task.spawn(processQueue)
end)

-- A refused action: put the table back the way the server says it is.
Rejected.OnClientEvent:Connect(function(_reason: string)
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
				Action:FireServer("chooseUps", selectedIds(latest))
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
		Hud.note(if isMyTurn(current) then pileNeeds(current) else "wait for your turn")
		return
	end
	playsMade += 1
	selected = {}
	TableView.anticipate(ids) -- the cards leave at once; the server's answer catches up
	Action:FireServer("play", ids)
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
	if current and isMyTurn(current) and current.mustFlip then
		Action:FireServer("flip", slot)
	end
end

-- The deck deals you in, and deals again after a game.
TableView.onDeckTapped = function()
	local current = view
	if not current then
		Hud.setCaption("DEALING")
		Action:FireServer("ready")
	elseif current.phase == "over" then
		Action:FireServer("newGame")
		task.delay(REDEAL_DELAY, function()
			Action:FireServer("ready")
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
	pileTapToken += 1
	local token = pileTapToken
	if pileTapPending then
		pileTapPending = false
		if isMyTurn(current) and current.canPickUp then
			Action:FireServer("pickup")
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
	Action:FireServer("leave")
end

Action:FireServer("sync")
