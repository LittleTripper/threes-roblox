--!nonstrict
--[[
	ThreesGameService: walk-up tables.

	A few tables stand in the lobby. Players walk up and sit; when every seated
	player is ready the game starts and bots fill the empty seats. The server
	owns each game and sends every player only what their seat may see.

	Client -> server:  Action(kind, payload)
		"ready"  "leave"  "sync"  "newGame"
		"chooseUps" { id, id, id }   "play" { id, ... }   "flip" slot   "pickup"
	Server -> client:  State(view, events, names, meta)   Rejected(reasonKey)
		meta = { tableName, seat, waiting, seats = { { name, isBot, empty, ready } } }
		meta = { left = true } when the player is no longer at a table
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local folder = ReplicatedStorage:WaitForChild("Threes")
local Rules = require(folder.ThreesRules)
local Bot = require(folder.ThreesBot)
local Action = folder.Remotes.Action
local State = folder.Remotes.State
local Rejected = folder.Remotes.Rejected

local template = ServerStorage:WaitForChild("ThreesTableTemplate")
local SEATS = template:GetAttribute("SeatCount") or 4
local TABLE_SPOTS = {
	Vector3.new(-27, 0.1, -27),
	Vector3.new(27, 0.1, -27),
	Vector3.new(-27, 0.1, 27),
	Vector3.new(27, 0.1, 27),
}
local SETUP_SECONDS = 45
local TURN_SECONDS = 60
local BOT_THINK_SECONDS = 2.2

local tables = {}
local seatOf = {} -- [player] = { table = T, seat = p }

----------------------------------------------------------------------
-- what everyone at the table is told
----------------------------------------------------------------------

local function seatName(T, p)
	local seat = T.seats[p]
	if seat.player then
		return seat.player.DisplayName
	end
	return seat.botName
end

local function describeSeats(T)
	local list, names = {}, {}
	for p, seat in ipairs(T.seats) do
		names[p] = seatName(T, p)
		list[p] = {
			name = names[p],
			isBot = seat.player == nil,
			empty = seat.player == nil and T.state == nil,
			ready = seat.ready,
		}
	end
	return list, names
end

local function sendTo(T, p, events)
	local player = T.seats[p].player
	if not player then
		return
	end
	local seats, names = describeSeats(T)
	local out = {}
	for _, event in ipairs(events or {}) do
		table.insert(out, Rules.redactEvent(event, p))
	end
	local view = T.state and Rules.viewFor(T.state, p) or nil
	State:FireClient(player, view, out, names, {
		tableName = T.model.Name,
		seat = p,
		waiting = T.state == nil,
		seats = seats,
	})
end

local function broadcast(T, events)
	for p = 1, SEATS do
		sendTo(T, p, events)
	end
end

-- Bots only sit at the table while they are playing.
local function refreshSeats(T)
	for p, seat in ipairs(T.seats) do
		local botPlays = T.state ~= nil and seat.player == nil
		seat.bot.Parent = botPlays and T.model or T.storage
		seat.part.Disabled = botPlays
		seat.prompt.Enabled = seat.player == nil and not botPlays
	end
end

local function humanCount(T)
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

local function backToWaiting(T)
	T.token = nil
	T.state = nil
	for _, seat in ipairs(T.seats) do
		seat.ready = false
	end
	refreshSeats(T)
	broadcast(T)
end

local function runGame(T)
	local token = {}
	T.token = token
	local random = Random.new()
	local rng = function(n)
		return random:NextInteger(1, n)
	end

	local state = Rules.newGame(SEATS, rng)
	T.state = state
	refreshSeats(T)
	for p, seat in ipairs(T.seats) do
		if not seat.player then
			Rules.chooseUps(state, p, Bot.chooseUps(Rules, state, p))
		end
	end
	broadcast(T)

	local deadline = os.clock() + SETUP_SECONDS
	while T.token == token and os.clock() < deadline do
		local waiting = false
		for p, seat in ipairs(T.seats) do
			if seat.player and not state.players[p].upsChosen then
				waiting = true
			end
		end
		if not waiting then
			break
		end
		task.wait(0.1)
	end
	if T.token ~= token then
		return
	end
	local _, beginEvents = Rules.beginPlay(state)
	broadcast(T, beginEvents)

	while T.token == token and state.phase == "play" do
		local p = state.turn
		if T.seats[p].player then
			local startCount = state.turnCount
			local turnDeadline = os.clock() + TURN_SECONDS
			while
				T.token == token
				and state.phase == "play"
				and state.turnCount == startCount
				and T.seats[p].player
				and os.clock() < turnDeadline
			do
				task.wait(0.1)
			end
			if T.token == token and state.phase == "play" and state.turnCount == startCount then
				-- out of time, or the player left: a bot plays the turn
				local ok, events = Bot.apply(Rules, state, p, Bot.chooseMove(Rules, state, p, rng))
				if ok then
					broadcast(T, events)
				end
			end
		else
			task.wait(BOT_THINK_SECONDS)
			if T.token ~= token then
				return
			end
			local ok, events = Bot.apply(Rules, state, p, Bot.chooseMove(Rules, state, p, rng))
			if ok then
				broadcast(T, events)
			else
				warn("Threes: bot move refused", events)
				backToWaiting(T)
				return
			end
		end
	end
end

----------------------------------------------------------------------
-- sitting down and getting up
----------------------------------------------------------------------

local function sit(T, p, player)
	local seat = T.seats[p]
	if seat.player or seatOf[player] or (T.state ~= nil) then
		return false
	end
	seat.player = player
	seat.ready = false
	seatOf[player] = { table = T, seat = p }
	refreshSeats(T)
	broadcast(T)
	return true
end

local function unsit(player)
	local info = seatOf[player]
	if not info then
		return
	end
	local T, p = info.table, info.seat
	seatOf[player] = nil
	T.seats[p].player = nil
	T.seats[p].ready = false
	if player.Parent then
		State:FireClient(player, nil, nil, nil, { left = true })
	end
	if humanCount(T) == 0 then
		backToWaiting(T) -- nobody left to play: clear the table
	else
		refreshSeats(T) -- mid-game, a bot takes over the empty seat
		broadcast(T)
	end
end

local function maybeStart(T)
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

local function makeTable(index, spot)
	local model = template:Clone()
	model.Name = "ThreesTable" .. index
	model:PivotTo(CFrame.new(spot))
	local storage = Instance.new("Folder")
	storage.Name = "ThreesBots" .. index
	storage.Parent = ServerStorage
	local T = { model = model, storage = storage, seats = {}, state = nil, token = nil }
	for p = 1, SEATS do
		local part = model:WaitForChild("Seat" .. p)
		local prompt = part:FindFirstChildOfClass("ProximityPrompt")
		local bot = model:WaitForChild("Bot" .. p)
		prompt.ObjectText = "Table " .. index
		T.seats[p] = {
			part = part,
			prompt = prompt,
			bot = bot,
			botName = bot:GetAttribute("DisplayName") or ("Bot " .. p),
			player = nil,
			ready = false,
		}
		prompt.Triggered:Connect(function(player)
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 and not T.seats[p].player and not seatOf[player] and T.state == nil then
				part:Sit(humanoid)
			end
		end)
		part:GetPropertyChangedSignal("Occupant"):Connect(function()
			local occupant = part.Occupant
			local current = T.seats[p].player
			if occupant then
				local player = Players:GetPlayerFromCharacter(occupant.Parent)
				if player and current ~= player then
					if not sit(T, p, player) then
						occupant.Sit = false
					end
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

local function cleanIds(payload)
	if type(payload) ~= "table" then
		return nil
	end
	local ids = {}
	for i = 1, 6 do
		local value = payload[i]
		if value == nil then
			break
		end
		if type(value) ~= "number" or value ~= math.floor(value) then
			return nil
		end
		ids[i] = value
	end
	return ids
end

local lastAction = {}

Action.OnServerEvent:Connect(function(player, kind, payload)
	if type(kind) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < 0.1 then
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
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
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
		if T.state and T.state.phase == "over" then
			backToWaiting(T)
		end
		return
	end

	local state = T.state
	if not state then
		return
	end
	local ok, result
	if kind == "chooseUps" or kind == "play" then
		-- the rules trust their argument types, so malformed ids stop here
		local ids = cleanIds(payload)
		if not ids then
			return
		end
		if kind == "chooseUps" then
			ok, result = Rules.chooseUps(state, p, ids)
		else
			ok, result = Rules.play(state, p, ids)
		end
	elseif kind == "flip" then
		if type(payload) ~= "number" or payload % 1 ~= 0 then
			return
		end
		ok, result = Rules.flipDown(state, p, payload)
	elseif kind == "pickup" then
		ok, result = Rules.pickUp(state, p)
	else
		return
	end
	if ok then
		broadcast(T, result)
	else
		Rejected:FireClient(player, tostring(result))
	end
end)

Players.PlayerRemoving:Connect(function(player)
	unsit(player)
	lastAction[player] = nil
end)
