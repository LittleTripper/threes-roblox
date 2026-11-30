--!strict
--[[
	PlayerData — what each player owns and wears, kept between visits.

	The only module that touches storage. A profile is loaded when a player
	arrives and saved when they leave, every few minutes, and when the server
	shuts down. If loading fails the player still plays with a fresh profile,
	but it is never saved, so a bad moment cannot overwrite their real one.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared.Catalog)
local Types = require(shared.Types)

type Profile = Types.Profile
type ProfileNote = Types.ProfileNote

local STORE_NAME = "ThreesPlayers1"
local ATTEMPTS = 3
local RETRY_SECONDS = 2
local AUTOSAVE_SECONDS = 180
local RECEIPTS_KEPT = 40

type Session = {
	profile: Profile,
	saveable: boolean, -- false when the real profile could not be loaded
	dirty: boolean,
}

local PlayerData = {}

local sessions: { [Player]: Session } = {}
local listeners: { (Player, Profile, ProfileNote?) -> () } = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("Threes: no data store here, so nothing will be saved (" .. tostring(result) .. ")")
	end
end

local function fresh(): Profile
	return { chips = Catalog.STARTING_CHIPS, owned = {}, wearing = {}, receipts = {} }
end

-- Makes a profile out of whatever was stored, dropping anything that is not as expected.
local function clean(stored: unknown): Profile
	local profile = fresh()
	if typeof(stored) ~= "table" then
		return profile
	end
	local data = stored :: { [string]: unknown }
	if typeof(data.chips) == "number" then
		profile.chips = math.max(0, math.floor(data.chips))
	end
	if typeof(data.owned) == "table" then
		for id, has in data.owned :: { [unknown]: unknown } do
			if typeof(id) == "string" and has == true and Catalog.item(id) then
				profile.owned[id] = true
			end
		end
	end
	if typeof(data.wearing) == "table" then
		for kind, id in data.wearing :: { [unknown]: unknown } do
			local item = if typeof(id) == "string" then Catalog.item(id) else nil
			if item and item.kind == kind and profile.owned[item.id] then
				profile.wearing[item.kind] = item.id
			end
		end
	end
	if typeof(data.receipts) == "table" then
		for _, receipt in data.receipts :: { unknown } do
			if typeof(receipt) == "string" then
				table.insert(profile.receipts, receipt)
			end
		end
	end
	return profile
end

local function key(player: Player): string
	return "player_" .. player.UserId
end

local function tell(player: Player, session: Session, note: ProfileNote?)
	session.dirty = true
	for _, listener in ipairs(listeners) do
		task.spawn(listener, player, session.profile, note)
	end
end

-- Calls `fn` whenever a profile is loaded or changes.
function PlayerData.onChanged(fn: (Player, Profile, ProfileNote?) -> ())
	table.insert(listeners, fn)
end

function PlayerData.get(player: Player): Profile?
	local session = sessions[player]
	return session and session.profile
end

-- Loads a player's profile. Yields.
function PlayerData.load(player: Player)
	local loaded: unknown, ok = nil, false
	local from = store
	if from then
		for attempt = 1, ATTEMPTS do
			local success, result = pcall(function()
				return from:GetAsync(key(player))
			end)
			if success then
				loaded, ok = result, true
				break
			end
			warn(("Threes: loading %s failed (try %d): %s"):format(player.Name, attempt, tostring(result)))
			task.wait(RETRY_SECONDS)
		end
	end
	if not player.Parent then
		return -- left while loading
	end
	local session: Session = { profile = if ok then clean(loaded) else fresh(), saveable = ok, dirty = false }
	sessions[player] = session
	tell(player, session, nil)
	session.dirty = false
end

-- Writes a player's profile if it has changed. Yields. Returns whether it is safely stored.
function PlayerData.save(player: Player): boolean
	local session = sessions[player]
	local to = store
	if not session or not to or not session.saveable then
		return false
	end
	if not session.dirty then
		return true
	end
	session.dirty = false
	local ok, problem = pcall(function()
		to:SetAsync(key(player), session.profile, { player.UserId })
	end)
	if not ok then
		session.dirty = true
		warn(("Threes: saving %s failed: %s"):format(player.Name, tostring(problem)))
	end
	return ok
end

function PlayerData.release(player: Player)
	PlayerData.save(player)
	sessions[player] = nil
end

function PlayerData.addChips(player: Player, amount: number, note: ProfileNote?)
	local session = sessions[player]
	if session then
		session.profile.chips += amount
		tell(player, session, note)
	end
end

-- Buys an item with chips. Returns nil on success, or why not.
function PlayerData.buy(player: Player, id: string): string?
	local session = sessions[player]
	local item = Catalog.item(id)
	if not session or not item then
		return "unknown"
	end
	local profile = session.profile
	if profile.owned[id] then
		return "owned"
	elseif profile.chips < item.price then
		return "chips"
	end
	profile.chips -= item.price
	profile.owned[id] = true
	profile.wearing[item.kind] = id -- you bought it to wear it
	tell(player, session, nil)
	return nil
end

-- Wears an owned item, or with id nil takes off whatever of that kind is worn.
function PlayerData.wear(player: Player, kind: Types.ItemKind, id: string?): string?
	local session = sessions[player]
	if not session or not table.find(Catalog.KINDS, kind) then
		return "unknown"
	end
	local profile = session.profile
	if id then
		local item = Catalog.item(id)
		if not item or item.kind ~= kind then
			return "unknown"
		elseif not profile.owned[id] then
			return "locked"
		end
	end
	profile.wearing[kind] = id :: any
	tell(player, session, nil)
	return nil
end

-- Pays out a Robux purchase exactly once. Returns true once the chips are safely stored.
function PlayerData.grantPurchase(player: Player, purchaseId: string, chips: number): boolean
	local session = sessions[player]
	if not session or not session.saveable then
		return false -- Roblox will offer the receipt again later
	end
	local profile = session.profile
	if table.find(profile.receipts, purchaseId) then
		return true
	end
	profile.chips += chips
	table.insert(profile.receipts, purchaseId)
	while #profile.receipts > RECEIPTS_KEPT do
		table.remove(profile.receipts, 1)
	end
	session.dirty = true
	if not PlayerData.save(player) then
		-- not stored: take it back and let Roblox retry, so chips are never paid twice or lost
		profile.chips -= chips
		table.remove(profile.receipts, table.find(profile.receipts, purchaseId) :: number)
		return false
	end
	tell(player, session, { earned = chips, bought = true })
	return true
end

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_SECONDS)
		for _, player in ipairs(Players:GetPlayers()) do
			task.spawn(PlayerData.save, player)
		end
	end
end)

game:BindToClose(function()
	local waiting = 0
	for _, player in ipairs(Players:GetPlayers()) do
		waiting += 1
		task.spawn(function()
			PlayerData.save(player)
			waiting -= 1
		end)
	end
	local deadline = os.clock() + 20
	while waiting > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

return PlayerData
