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
local Rules = require(shared.ThreesRules)
local Types = require(shared.Types)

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
local TABLE_SPOTS = {
	Vector3.new(-27, 0.1, -27),
	Vector3.new(27, 0.1, -27),
	Vector3.new(-27, 0.1, 27),
	Vector3.new(27, 0.1, 27),
}
local SETUP_SECONDS = 45 -- time to pick saved cards before the house picks for you
local TURN_SECONDS = 60 -- time to move before the house moves for you
local BOT_THINK_SECONDS = 2.2
local POLL_SECONDS = 0.1
local MIN_ACTION_GAP = 0.1 -- seconds; faster actions from one player are dropped
local MAX_IDS = 6 -- most card ids any action carries (setup sends 3, a play at most 4)

type SeatRecord = {
	part: Seat,
	prompt: ProximityPrompt,
	bot: Model,
	botName: string,
	player: Player?,
	ready: boolean,
}

type GameTable = {
	model: Model,
	storage: Folder, -- where this table's animals wait while they are not playing
	seats: { SeatRecord },
	state: GameState?,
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
	for p = 1, #T.seats do
		sendTo(T, p, events)
	end
end

-- The animals sit at the table only while they are playing.
local function refreshSeats(T: GameTable)
	for _, seat in ipairs(T.seats) do
		local botPlays = T.state ~= nil and seat.player == nil
		seat.bot.Parent = if botPlays then T.model else T.storage
		seat.part.Disabled = botPlays
		seat.prompt.Enabled = seat.player == nil and not botPlays
	end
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
end

----------------------------------------------------------------------
-- sitting down and getting up
----------------------------------------------------------------------

local function sit(T: GameTable, p: number, player: Player): boolean
	local seat = T.seats[p]
	if seat.player or seatOf[player] or T.state ~= nil then
		return false
	end
	seat.player = player
	seat.ready = false
	seatOf[player] = { table = T, seat = p }
	refreshSeats(T)
	broadcast(T)
	return true
end

local function unsit(player: Player)
	local info = seatOf[player]
	if not info then
		return
	end
	local T, p = info.table, info.seat
	seatOf[player] = nil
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

local function makeTable(index: number, spot: Vector3): GameTable
	local model = template:Clone()
	model.Name = "ThreesTable" .. index
	model:PivotTo(CFrame.new(spot))
	local storage = Instance.new("Folder")
	storage.Name = "ThreesBots" .. index
	storage.Parent = ServerStorage

	local T: GameTable = { model = model, storage = storage, seats = {}, state = nil, token = nil }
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
		}
		prompt.Triggered:Connect(function(player: Player)
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local free = not T.seats[p].player and not seatOf[player] and T.state == nil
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

-- A list of whole-number card ids from an untrusted payload, or nil if it is anything else.
local function cleanIds(payload: unknown): { number }?
	if typeof(payload) ~= "table" then
		return nil
	end
	local list = payload :: { unknown }
	local ids: { number } = {}
	for i = 1, MAX_IDS do
		local value = list[i]
		if value == nil then
			break
		end
		if typeof(value) ~= "number" or value % 1 ~= 0 then
			return nil
		end
		ids[i] = value
	end
	return ids
end

-- A whole number from an untrusted payload, or nil.
local function cleanSlot(payload: unknown): number?
	if typeof(payload) == "number" and payload % 1 == 0 then
		return payload
	end
	return nil
end

-- Runs a rules action for a seated player. Returns nil when the payload is malformed.
local function applyAction(
	state: GameState,
	p: number,
	kind: string,
	payload: unknown
): (boolean?, ({ GameEvent } | Types.Refusal)?)
	if kind == "chooseUps" or kind == "play" then
		local ids = cleanIds(payload)
		if not ids then
			return nil, nil
		elseif kind == "chooseUps" then
			return Rules.chooseUps(state, p, ids)
		end
		return Rules.play(state, p, ids)
	elseif kind == "flip" then
		local slot = cleanSlot(payload)
		if not slot then
			return nil, nil
		end
		return Rules.flipDown(state, p, slot)
	elseif kind == "pickup" then
		return Rules.pickUp(state, p)
	end
	return nil, nil
end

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
	local ok, outcome = applyAction(state, p, kind, payload)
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
