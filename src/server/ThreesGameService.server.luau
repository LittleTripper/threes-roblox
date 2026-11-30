--!strict
--[[
	ThreesGameService — the walk-up tables.

	Tables stand in the card rooms. Players walk up and sit; when every seated
	player is ready the game starts and the house animals fill the empty seats.
	The server owns each game and sends every player only what their seat may see.

	The remote protocol is described in Types (ActionKind, TableMeta).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Bot = require(shared.ThreesBot)
local Catalog = require(shared.Catalog)
local Looks = require(shared.Looks)
local Rules = require(shared.ThreesRules)
local Types = require(shared.Types)

local Actions = require(script.Parent.Actions)
local DoorLamps = require(script.Parent.DoorLamps)
local PlayerData = require(script.Parent.PlayerData)

type GameState = Types.GameState
type GameEvent = Types.GameEvent
type SeatInfo = Types.SeatInfo
type TableMeta = Types.TableMeta

local remotes = shared:WaitForChild("Remotes")
local Action = remotes:WaitForChild("Action") :: RemoteEvent
local State = remotes:WaitForChild("State") :: RemoteEvent
local Rejected = remotes:WaitForChild("Rejected") :: RemoteEvent

local template = ServerStorage:WaitForChild("ThreesTableTemplate") :: Model

local SEATS: number = (template:GetAttribute("SeatCount") :: number?) or 4
-- One table in each bay of the club (the same spots as Club.tableSpot in ThreesLobbyBuilder).
local TABLE_SPOTS = {
	Vector3.new(-21, 0.1, -78.5),
	Vector3.new(21, 0.1, -78.5),
	Vector3.new(-21, 0.1, -111.5),
	Vector3.new(21, 0.1, -111.5),
}
local READY_WAIT_SECONDS = 20 -- after the first tap on the deck, how long the rest have to tap too
local SETUP_SECONDS = 45 -- time to pick saved cards before the house picks for you
local TURN_SECONDS = 60 -- time to move before the house moves for you
local BOT_THINK_SECONDS = 2.2
local POLL_SECONDS = 0.1
local MIN_ACTION_GAP = 0.1 -- seconds; faster actions from one player are dropped

type SeatRecord = {
	part: Seat,
	prompt: ProximityPrompt,
	bot: Model,
	botName: string,
	player: Player?,
	ready: boolean,
	skin: Model?, -- the animal sitting in for a player who wears a character
	skinId: string?,
}

type GameTable = {
	index: number,
	model: Model,
	storage: Folder, -- where this table's animals wait while they are not playing
	seats: { SeatRecord },
	state: GameState?,
	dealPending: boolean, -- a deal-anyway timer is running (see dealAnywayLater)
	token: {}?, -- identity of the running game; replaced or cleared to stop its loop
}

local tables: { GameTable } = {}
local seatOf: { [Player]: { table: GameTable, seat: number } } = {}
local lastAction: { [Player]: number } = {}

----------------------------------------------------------------------
-- what everyone at the table is told
----------------------------------------------------------------------

local function seatName(seat: SeatRecord): string
	local player = seat.player
	return if player then player.DisplayName else seat.botName
end

local function describeSeats(T: GameTable): ({ SeatInfo }, { string })
	local list: { SeatInfo }, names: { string } = {}, {}
	for p, seat in ipairs(T.seats) do
		names[p] = seatName(seat)
		list[p] = {
			name = names[p],
			isBot = seat.player == nil,
			empty = seat.player == nil and T.state == nil,
			ready = seat.ready,
		}
	end
	return list, names
end

local function sendTo(T: GameTable, p: number, events: { GameEvent }?)
	local player = T.seats[p].player
	if not player then
		return
	end
	local seats, names = describeSeats(T)
	local visible: { GameEvent } = {}
	for _, event in ipairs(events or {}) do
		table.insert(visible, Rules.redactEvent(event, p))
	end
	local state = T.state
	local meta: TableMeta = {
		tableName = T.model.Name,
		seat = p,
		waiting = state == nil,
		seats = seats,
	}
	State:FireClient(player, if state then Rules.viewFor(state, p) else nil, visible, names, meta)
end

local function broadcast(T: GameTable, events: { GameEvent }?)
	for _, event in ipairs(events or {}) do
		if event.type == "win" then
			-- the winner's own win moment plays for everyone at the table
			local winner = T.seats[event.player].player
			local profile = winner and PlayerData.get(winner)
			T.model:SetAttribute("WinMoment", profile and profile.wearing[Catalog.WIN])
		end
	end
	for p = 1, #T.seats do
		sendTo(T, p, events)
	end
end

-- Whether cards are in play. A finished game still lies on the table until someone clears it,
-- but it no longer keeps anyone from sitting down.
local function inPlay(T: GameTable): boolean
	local state = T.state
	return state ~= nil and (state.phase :: Types.Phase) ~= "over"
end

-- A player who wears a character sits as that animal: it takes their chair and their own
-- avatar is hidden. Everyone else's client then brings it to life like any house animal.
local function dressSeat(T: GameTable, p: number, seat: SeatRecord)
	local player = seat.player
	local profile = player and PlayerData.get(player)
	local wornId = profile and profile.wearing[Catalog.CHARACTER]
	local item = if wornId then Catalog.item(wornId) else nil
	local source = if item and item.bot then template:FindFirstChild("Bot" .. item.bot) else nil
	local wanted = if item and source then item.id else nil
	if seat.skinId ~= wanted then
		if seat.skin then
			seat.skin:Destroy()
		end
		seat.skin, seat.skinId = nil, wanted
		if source and source:IsA("Model") then
			local skin = source:Clone()
			skin.Name = "Bot" .. p
			Looks.tint(skin, if item then item.tint else nil)
			skin:PivotTo(seat.bot:GetPivot())
			skin.Parent = T.model
			seat.skin = skin
		end
	end
	local character = player and player.Character
	if character then
		Looks.setHidden(character, wanted ~= nil)
	end
end

-- The animals sit at the table only while they are playing. The lamps over the room's
-- door show how many friends are inside.
local function refreshSeats(T: GameTable)
	local taken: { boolean } = {}
	for p, seat in ipairs(T.seats) do
		local botPlays = T.state ~= nil and seat.player == nil
		dressSeat(T, p, seat)
		seat.bot.Parent = if botPlays then T.model else T.storage
		seat.part.Disabled = botPlays and inPlay(T)
		seat.prompt.Enabled = seat.player == nil and not inPlay(T)
		taken[p] = seat.player ~= nil
	end
	DoorLamps.show(T.index, taken)
end

local function humanCount(T: GameTable): number
	local count = 0
	for _, seat in ipairs(T.seats) do
		if seat.player then
			count += 1
		end
	end
	return count
end

----------------------------------------------------------------------
-- one game
----------------------------------------------------------------------

local function backToWaiting(T: GameTable)
	T.token = nil
	T.state = nil
	for _, seat in ipairs(T.seats) do
		seat.ready = false
	end
	refreshSeats(T)
	broadcast(T)
end

-- Everyone who played to the end earns chips; the winner earns more.
local function payOut(T: GameTable, winner: number)
	for p, seat in ipairs(T.seats) do
		local player = seat.player
		if player then
			local won = p == winner
			local chips = Catalog.PAY_FOR_PLAYING + (if won then Catalog.PAY_FOR_WINNING else 0)
			PlayerData.addChips(player, chips, { earned = chips, won = won })
		end
	end
end

-- Lets the house make the move for seat p. Returns false if the rules refused it.
local function houseMove(T: GameTable, state: GameState, p: number, rng: Types.Rng): boolean
	local ok, outcome = Bot.apply(state, p, Bot.chooseMove(state, p, rng))
	if ok and typeof(outcome) == "table" then
		broadcast(T, outcome)
		return true
	end
	return false
end

local function runGame(T: GameTable)
	local token = {}
	T.token = token
	local function running(): boolean
		return T.token == token
	end

	local random = Random.new()
	local function rng(n: number): number
		return random:NextInteger(1, n)
	end

	local state = Rules.newGame(#T.seats, rng)
	T.state = state
	refreshSeats(T)
	for p, seat in ipairs(T.seats) do
		if not seat.player then
			Rules.chooseUps(state, p, Bot.chooseUps(state, p))
		end
	end
	broadcast(T)

	-- setup: wait for every human to pick their saved cards
	local deadline = os.clock() + SETUP_SECONDS
	while running() and os.clock() < deadline do
		local waiting = false
		for p, seat in ipairs(T.seats) do
			if seat.player and not state.players[p].upsChosen then
				waiting = true
			end
		end
		if not waiting then
			break
		end
		task.wait(POLL_SECONDS)
	end
	if not running() then
		return
	end
	local began, beginOutcome = Rules.beginPlay(state)
	if began and typeof(beginOutcome) == "table" then
		broadcast(T, beginOutcome)
	end

	-- play: `phase` is re-read through a function because moves change it between checks
	local function playing(): boolean
		return running() and (state.phase :: Types.Phase) == "play"
	end
	while playing() do
		local p = state.turn
		if T.seats[p].player then
			local startCount = state.turnCount
			local turnDeadline = os.clock() + TURN_SECONDS
			while playing() and state.turnCount == startCount and T.seats[p].player and os.clock() < turnDeadline do
				task.wait(POLL_SECONDS)
			end
			if playing() and state.turnCount == startCount then
				-- out of time, or the player left: the house plays the turn
				houseMove(T, state, p, rng)
			end
		else
			task.wait(BOT_THINK_SECONDS)
			if not running() then
				return
			end
			if not houseMove(T, state, p, rng) then
				warn("Threes: the house's move was refused; clearing the table")
				backToWaiting(T)
				return
			end
		end
	end
	local winner = state.winner
	if running() and winner then
		payOut(T, winner)
		refreshSeats(T) -- the game is over: the empty chairs can be taken again
	end
end

----------------------------------------------------------------------
-- sitting down and getting up
----------------------------------------------------------------------

local function sit(T: GameTable, p: number, player: Player): boolean
	local seat = T.seats[p]
	if seat.player or seatOf[player] or inPlay(T) then
		return false
	end
	seat.player = player
	seat.ready = false
	seatOf[player] = { table = T, seat = p }
	if T.state then
		backToWaiting(T) -- a friend joining clears the finished game so everyone can deal again
	else
		refreshSeats(T)
		broadcast(T)
	end
	return true
end

local function unsit(player: Player)
	local info = seatOf[player]
	if not info then
		return
	end
	local T, p = info.table, info.seat
	seatOf[player] = nil
	local character = player.Character
	if character then
		Looks.setHidden(character, false)
	end
	T.seats[p].player = nil
	T.seats[p].ready = false
	if player.Parent then
		local meta: TableMeta = { left = true }
		State:FireClient(player, nil, nil, nil, meta)
	end
	if humanCount(T) == 0 then
		backToWaiting(T) -- nobody left to play: clear the table
	else
		refreshSeats(T) -- mid-game, the house takes over the empty seat
		broadcast(T)
	end
end

local function maybeStart(T: GameTable)
	if T.state ~= nil or humanCount(T) == 0 then
		return
	end
	for _, seat in ipairs(T.seats) do
		if seat.player and not seat.ready then
			return
		end
	end
	task.spawn(runGame, T)
end

-- One friend who never taps the deck must not hold up the table: a while after the first
-- player is ready, the deal goes ahead with everyone seated.
local function dealAnywayLater(T: GameTable)
	if T.state ~= nil or T.dealPending then
		return
	end
	T.dealPending = true
	task.delay(READY_WAIT_SECONDS, function()
		T.dealPending = false
		if T.state ~= nil then
			return
		end
		local anyoneReady = false
		for _, seat in ipairs(T.seats) do
			anyoneReady = anyoneReady or (seat.player ~= nil and seat.ready)
		end
		if anyoneReady then
			for _, seat in ipairs(T.seats) do
				seat.ready = seat.player ~= nil
			end
			maybeStart(T)
		end
	end)
end

local function makeTable(index: number, spot: Vector3): GameTable
	local model = template:Clone()
	model.Name = "ThreesTable" .. index
	model:PivotTo(CFrame.new(spot))
	local storage = Instance.new("Folder")
	storage.Name = "ThreesBots" .. index
	storage.Parent = ServerStorage

	local T: GameTable =
		{ index = index, model = model, storage = storage, seats = {}, state = nil, dealPending = false, token = nil }
	for p = 1, SEATS do
		local part = model:WaitForChild("Seat" .. p) :: Seat
		local prompt = part:FindFirstChildOfClass("ProximityPrompt")
		assert(prompt, "Seat" .. p .. " needs a ProximityPrompt")
		local bot = model:WaitForChild("Bot" .. p) :: Model
		prompt.ObjectText = "Table " .. index
		T.seats[p] = {
			part = part,
			prompt = prompt,
			bot = bot,
			botName = (bot:GetAttribute("DisplayName") :: string?) or ("Bot " .. p),
			player = nil,
			ready = false,
			skin = nil,
			skinId = nil,
		}
		prompt.Triggered:Connect(function(player: Player)
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local free = not T.seats[p].player and not seatOf[player] and not inPlay(T)
			if humanoid and humanoid.Health > 0 and free then
				part:Sit(humanoid)
			end
		end)
		part:GetPropertyChangedSignal("Occupant"):Connect(function()
			local occupant = part.Occupant
			local current = T.seats[p].player
			if occupant then
				local character = occupant.Parent
				local player = character and Players:GetPlayerFromCharacter(character)
				if player and current ~= player and not sit(T, p, player) then
					occupant.Sit = false
				end
			elseif current then
				unsit(current)
			end
		end)
	end
	model.Parent = workspace
	refreshSeats(T)
	return T
end

for index, spot in ipairs(TABLE_SPOTS) do
	tables[index] = makeTable(index, spot)
end

----------------------------------------------------------------------
-- player actions
----------------------------------------------------------------------

Action.OnServerEvent:Connect(function(player: Player, kind: unknown, payload: unknown)
	if typeof(kind) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < MIN_ACTION_GAP then
		return
	end
	lastAction[player] = now

	local info = seatOf[player]
	if not info then
		return
	end
	local T, p = info.table, info.seat

	if kind == "sync" then
		sendTo(T, p)
		return
	elseif kind == "leave" then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Sit = false
		end
		if seatOf[player] then
			unsit(player)
		end
		return
	elseif kind == "ready" then
		if T.state == nil then
			T.seats[p].ready = true
			broadcast(T)
			maybeStart(T)
			dealAnywayLater(T)
		end
		return
	elseif kind == "newGame" then
		local finished = T.state
		if finished and finished.phase == "over" then
			backToWaiting(T)
		end
		return
	end

	local state = T.state
	if not state then
		return
	end
	local ok, outcome = Actions.apply(state, p, kind, payload)
	if ok and typeof(outcome) == "table" then
		broadcast(T, outcome)
	elseif ok == false then
		Rejected:FireClient(player, tostring(outcome))
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	unsit(player)
	lastAction[player] = nil
end)
