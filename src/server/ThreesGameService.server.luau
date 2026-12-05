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

local Actions = require(shared:WaitForChild("Actions"))
local Animal = require(shared:WaitForChild("Animal"))
local PlayerData = require(script.Parent.PlayerData)
local Seating = require(script.Parent.Seating)
local TablePerks = require(script.Parent.TablePerks)

type GameState = Types.GameState
type TableMeta = Types.TableMeta

local remotes = shared:WaitForChild("Remotes")
local Action = remotes:WaitForChild("Action") :: RemoteEvent
local State = remotes:WaitForChild("State") :: RemoteEvent
local Rejected = remotes:WaitForChild("Rejected") :: RemoteEvent
local Peek = remotes:WaitForChild("Peek") :: RemoteEvent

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

type GameTable = Seating.GameTable

local tables: { GameTable } = {}
local seatOf: { [Player]: { table: GameTable, seat: number } } = {}
local lastAction: { [Player]: number } = {}

----------------------------------------------------------------------
-- one game
----------------------------------------------------------------------

local function backToWaiting(T: GameTable)
	T.token = nil
	T.state = nil
	for _, seat in ipairs(T.seats) do
		seat.ready = false
	end
	Seating.refreshSeats(T)
	Seating.broadcast(T)
end

-- Everyone who played to the end earns chips; the winner earns more.
local function payOut(T: GameTable, winner: number)
	for p, seat in ipairs(T.seats) do
		local player = seat.player
		if player then
			local won = p == winner
			local base = Catalog.PAY_FOR_PLAYING + (if won then Catalog.PAY_FOR_WINNING else 0)
			local chips = TablePerks.pay(player, base)
			PlayerData.addChips(player, chips, { earned = chips, won = won })
		end
	end
end

-- Lets the house make the move for seat p. Returns false if the rules refused it.
local function houseMove(T: GameTable, state: GameState, p: number, rng: Types.Rng): boolean
	local ok, outcome = Bot.apply(state, p, Bot.chooseMove(state, p, rng))
	if ok and typeof(outcome) == "table" then
		Seating.broadcast(T, outcome)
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

	-- friends only: the seats nobody took sit this game out
	local absent: { [number]: boolean } = {}
	if not T.houseFills then
		for p, seat in ipairs(T.seats) do
			absent[p] = seat.player == nil
		end
	end
	local state = Rules.newGame(#T.seats, rng, nil, nil, absent)
	T.state = state
	Seating.refreshSeats(T)
	for p, seat in ipairs(T.seats) do
		if not seat.player and not absent[p] then
			Rules.chooseUps(state, p, Bot.chooseUps(state, p))
		end
	end
	Seating.broadcast(T)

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
		Seating.broadcast(T, beginOutcome)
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
		Seating.refreshSeats(T) -- the game is over: the empty chairs can be taken again
	end
end

----------------------------------------------------------------------
-- sitting down and getting up
----------------------------------------------------------------------

local function sit(T: GameTable, p: number, player: Player): boolean
	local seat = T.seats[p]
	if seat.player or seatOf[player] or Seating.inPlay(T) then
		return false
	end
	seat.player = player
	seat.ready = false
	seatOf[player] = { table = T, seat = p }
	if T.state then
		backToWaiting(T) -- a friend joining clears the finished game so everyone can deal again
	else
		Seating.refreshSeats(T)
		Seating.broadcast(T)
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
	local body = player.Character and Animal.bodyOf(player.Character)
	if body then
		Looks.setHidden(body, false)
	end
	T.seats[p].player = nil
	T.seats[p].ready = false
	if player.Parent then
		local meta: TableMeta = { left = true }
		State:FireClient(player, nil, nil, nil, meta)
	end
	if Seating.humanCount(T) == 0 then
		T.houseFills = true -- the next friend to sit finds the table as it always starts
		T.perks = true
		backToWaiting(T) -- nobody left to play: clear the table
	else
		Seating.refreshSeats(T) -- mid-game, the house takes over the empty seat
		Seating.broadcast(T)
	end
end

-- A table can deal with one friend if the house fills the rest; friends only needs two.
local function enoughToDeal(T: GameTable): boolean
	return Seating.humanCount(T) >= (if T.houseFills then 1 else Rules.MIN_PLAYERS)
end

local function maybeStart(T: GameTable)
	if T.state ~= nil or not enoughToDeal(T) then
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

-- The house animal for seat p: the template marks where each sits and who it is; the
-- animal itself is built from the character kit like everybody else.
local function houseAnimal(model: Model, p: number): Model
	local marker = model:WaitForChild("Bot" .. p) :: Model
	local name = marker:GetAttribute("DisplayName")
	local animal = Animal.seat(Animal.Presets.of(if typeof(name) == "string" then string.lower(name) else nil))
	animal.Name = marker.Name
	animal:SetAttribute("DisplayName", name)
	animal:PivotTo(marker:GetPivot())
	animal.Parent = model
	marker:Destroy()
	return animal
end

local function makeTable(index: number, spot: Vector3): GameTable
	local model = template:Clone()
	model.Name = "ThreesTable" .. index
	model:PivotTo(CFrame.new(spot))
	local storage = Instance.new("Folder")
	storage.Name = "ThreesBots" .. index
	storage.Parent = ServerStorage

	local T: GameTable = {
		index = index,
		model = model,
		storage = storage,
		seats = {},
		state = nil,
		houseFills = true,
		perks = true,
		dealPending = false,
		token = nil,
	}
	for p = 1, SEATS do
		local part = model:WaitForChild("Seat" .. p) :: Seat
		local prompt = part:FindFirstChildOfClass("ProximityPrompt")
		assert(prompt, "Seat" .. p .. " needs a ProximityPrompt")
		local bot = houseAnimal(model, p)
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
			local free = not T.seats[p].player and not seatOf[player] and not Seating.inPlay(T)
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
	Seating.refreshSeats(T)
	return T
end

for index, spot in ipairs(TABLE_SPOTS) do
	tables[index] = makeTable(index, spot)
end
TablePerks.start()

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
		Seating.sendTo(T, p)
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
	elseif kind == "house" then
		-- anyone seated may choose, before the deal, whether the house fills empty seats
		if T.state == nil and typeof(payload) == "boolean" and payload ~= T.houseFills then
			T.houseFills = payload
			for _, seat in ipairs(T.seats) do
				seat.ready = false -- a changed table is agreed to afresh
			end
			Seating.broadcast(T)
		end
		return
	elseif kind == "perks" then
		-- likewise whether perks (see Perks) may be used in the next game
		if T.state == nil and typeof(payload) == "boolean" and payload ~= T.perks then
			T.perks = payload
			for _, seat in ipairs(T.seats) do
				seat.ready = false
			end
			Seating.broadcast(T)
		end
		return
	elseif kind == "peek" then
		local state = T.state
		if state and typeof(payload) == "number" then
			local card, refused = TablePerks.peek(state, T.perks, p, player, payload)
			if card then
				Peek:FireClient(player, payload, card)
			else
				Rejected:FireClient(player, refused or "NoSuchCard")
			end
		end
		return
	elseif kind == "ready" then
		if T.state == nil then
			if not enoughToDeal(T) then
				Rejected:FireClient(player, "NeedTwoPlayers")
				return
			end
			T.seats[p].ready = true
			Seating.broadcast(T)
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
		Seating.broadcast(T, outcome)
	elseif ok == false then
		Rejected:FireClient(player, tostring(outcome))
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	unsit(player)
	lastAction[player] = nil
end)
