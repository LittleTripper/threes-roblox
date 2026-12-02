--!strict
--[[
	PlayerData — what each player owns and wears, kept between visits.

	The only module that touches storage. A profile is loaded when a player
	arrives and saved when they leave, every few minutes, and when the server
	shuts down.

	Three promises, each covered by PlayerDataTests:
	- If loading fails the player still plays, on a stand-in profile that is never
	  saved, so a bad moment cannot overwrite their real one. The real one is asked
	  for again every half minute and what they did meanwhile is added to it.
	- Two saves for one player never overlap, and a server holding an old copy
	  (the player has since saved somewhere else) never overwrites the newer one.
	- A Robux purchase is paid out exactly once, and only once it is stored.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared.Catalog)
local Types = require(shared.Types)

type Profile = Types.Profile
type ProfileNote = Types.ProfileNote

local STORE_NAME = "ThreesPlayers1"
local STUDIO_STORE_NAME = "ThreesPlayersStudio1" -- test sessions never touch real profiles
local ATTEMPTS = 3
local RETRY_SECONDS = 2
local RELOAD_SECONDS = 30 -- how often a profile that failed to load is tried again
local AUTOSAVE_SECONDS = 180
local SHUTDOWN_SECONDS = 20 -- the longest a closing server waits for its saves
local RECEIPTS_KEPT = 40
local NO_STUDIO_ACCESS = "Studio access to APIs is not allowed"

-- The two things asked of storage. `update` must behave like DataStore:UpdateAsync:
-- `change` gets what is stored now and returns what to store, or nil to leave it alone.
export type Store = {
	get: (key: string) -> unknown,
	update: (key: string, userId: number, change: (stored: unknown) -> unknown) -> (),
}

type Session = {
	profile: Profile,
	saveable: boolean, -- false while the real profile has not been loaded
	dirty: boolean,
	saving: boolean, -- a write is under way; the next one waits its turn
	granting: boolean, -- a Robux purchase is being stored; its chips cannot be spent yet
	version: number, -- counts this profile's saves, so an older copy never overwrites a newer one
}

local PlayerData = {}

-- Timings, here so the tests can shorten them.
PlayerData.RETRY_SECONDS = RETRY_SECONDS
PlayerData.RELOAD_SECONDS = RELOAD_SECONDS
-- A stand-in profile cannot claim the daily reward (it could be claimed again once the
-- real one loads). Studio has no storage at all, so the shop service turns this on there.
PlayerData.dailyWithoutSaving = false

local sessions: { [Player]: Session } = {}
local listeners: { (Player, Profile, ProfileNote?) -> () } = {}
local store: Store? = nil

local function fresh(): Profile
	return {
		chips = Catalog.STARTING_CHIPS,
		owned = {},
		wearing = {},
		receipts = {},
		daily = { day = 0, streak = 0 },
		toured = false,
	}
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
	if typeof(data.daily) == "table" then
		local daily = data.daily :: { [string]: unknown }
		if typeof(daily.day) == "number" and typeof(daily.streak) == "number" then
			profile.daily = {
				day = math.max(0, math.floor(daily.day)),
				streak = math.clamp(math.floor(daily.streak), 0, #Catalog.DAILY_CHIPS),
			}
		end
	end
	profile.toured = data.toured == true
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

-- One read from storage. Returns whether it worked and what was there.
local function read(from: Store, player: Player): (boolean, unknown)
	return pcall(function(): unknown
		return from.get(key(player))
	end)
end

local function storedVersion(stored: unknown): number
	if typeof(stored) == "table" then
		local version = (stored :: { [string]: unknown }).version
		if typeof(version) == "number" then
			return version
		end
	end
	return 0
end

-- The real profile arrived late: what was earned, bought and put on meanwhile is added to it.
local function adopt(session: Session, stored: unknown)
	local playing = session.profile
	local real = clean(stored)
	real.chips = math.max(0, real.chips + playing.chips - Catalog.STARTING_CHIPS)
	for id in playing.owned do
		real.owned[id] = true
	end
	for kind, id in playing.wearing do
		real.wearing[kind] = id
	end
	-- the same table stays in use, so nobody is left holding the stand-in
	real.toured = real.toured or playing.toured -- a tour watched while waiting still counts
	playing.chips, playing.owned, playing.wearing, playing.receipts, playing.daily, playing.toured =
		real.chips, real.owned, real.wearing, real.receipts, real.daily, real.toured
	session.version = storedVersion(stored)
	session.saveable = true
end

-- Keeps asking for a profile that could not be loaded, for as long as the player stays.
local function reloadLater(player: Player, session: Session)
	task.spawn(function()
		while sessions[player] == session and not session.saveable do
			task.wait(PlayerData.RELOAD_SECONDS)
			local from = store
			if sessions[player] ~= session or not from then
				return
			end
			local ok, stored = read(from, player)
			if ok and sessions[player] == session then
				adopt(session, stored)
				tell(player, session, nil)
			elseif not ok and string.find(tostring(stored), NO_STUDIO_ACCESS, 1, true) then
				return -- Studio with API access off: asking again only fills the output with errors
			end
		end
	end)
end

-- Loads a player's profile. Yields. If storage cannot be read the player gets a stand-in
-- profile that is never saved, and the real one is merged in when it can be read.
function PlayerData.load(player: Player)
	local loaded: unknown, ok = nil, false
	local from = store
	if from then
		for attempt = 1, ATTEMPTS do
			local success, result = read(from, player)
			if success then
				loaded, ok = result, true
				break
			end
			warn(("Threes: loading %s failed (try %d): %s"):format(player.Name, attempt, tostring(result)))
			if attempt < ATTEMPTS then
				task.wait(PlayerData.RETRY_SECONDS)
			end
		end
	end
	if not player.Parent then
		return -- left while loading
	end
	local session: Session = {
		profile = if ok then clean(loaded) else fresh(),
		saveable = ok,
		dirty = false,
		saving = false,
		granting = false,
		version = storedVersion(loaded),
	}
	sessions[player] = session
	tell(player, session, nil)
	session.dirty = false
	if from and not ok then
		reloadLater(player, session)
	end
end

local function copy<K, V>(from: { [K]: V }): { [K]: V }
	return table.clone(from)
end

-- Writes a player's profile if it has changed. Yields. Returns whether it is safely stored.
-- Writes for one player never overlap, so an older picture cannot land on top of a newer one.
function PlayerData.save(player: Player): boolean
	local session = sessions[player]
	local to = store
	if not session or not to or not session.saveable then
		return false
	end
	while session.saving do
		task.wait()
	end
	if not session.saveable then
		return false
	elseif not session.dirty then
		return true
	end
	session.saving = true
	session.dirty = false
	local profile = session.profile
	local picture = {
		version = session.version + 1,
		chips = profile.chips,
		owned = copy(profile.owned),
		wearing = copy(profile.wearing),
		receipts = copy(profile.receipts),
		daily = copy(profile.daily),
		toured = profile.toured,
	}
	local overtaken = false
	local ok, problem = pcall(function()
		to.update(key(player), player.UserId, function(stored: unknown): unknown
			overtaken = storedVersion(stored) > session.version
			return if overtaken then nil else picture
		end)
	end)
	session.saving = false
	if not ok then
		session.dirty = true
		warn(("Threes: saving %s failed: %s"):format(player.Name, tostring(problem)))
		return false
	elseif overtaken then
		-- another server has saved this player since we loaded them: ours is the old copy
		session.saveable = false
		warn(("Threes: %s has a newer save elsewhere; this server will not overwrite it"):format(player.Name))
		return false
	end
	session.version = picture.version
	return true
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

-- Takes chips for something bought at the table. False (and nothing taken) if the
-- player's profile is not loaded or does not hold that many.
function PlayerData.spendChips(player: Player, amount: number): boolean
	local session = sessions[player]
	if not session or amount < 0 or session.profile.chips < amount then
		return false
	end
	session.profile.chips -= amount
	tell(player, session, nil)
	return true
end

-- Today, as a day number. A field so the tests can move the calendar.
function PlayerData.today(): number
	return Catalog.dayOf(os.time())
end

-- Pays today's daily reward. Returns nil on success, or why not: "claimed" (already had
-- today's) or "later" (the profile has not loaded, so it could not be recorded).
function PlayerData.claimDaily(player: Player): string?
	local session = sessions[player]
	if not session or not (session.saveable or PlayerData.dailyWithoutSaving) then
		return "later"
	end
	local profile = session.profile
	local today = PlayerData.today()
	local streak, chips = Catalog.dailyOffer(profile.daily, today)
	if not streak or not chips then
		return "claimed"
	end
	profile.daily = { day = today, streak = streak }
	profile.chips += chips
	tell(player, session, { earned = chips, daily = true })
	return nil
end

-- Records that the player has been shown the first-visit tour, so it is not shown again.
function PlayerData.markToured(player: Player)
	local session = sessions[player]
	if session and not session.profile.toured then
		session.profile.toured = true
		tell(player, session)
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
	elseif session.granting then
		return "wait" -- chips from a purchase that may yet be taken back must not be spent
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
		elseif not profile.owned[id] and item.price > 0 then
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
	session.granting = true
	local stored = PlayerData.save(player)
	session.granting = false
	if not stored then
		-- not stored: take it back and let Roblox retry, so chips are never paid twice or lost
		profile.chips -= chips
		table.remove(profile.receipts, table.find(profile.receipts, purchaseId) :: number)
		return false
	end
	tell(player, session, { earned = chips, bought = true })
	return true
end

-- Chooses where profiles are kept. The tests pass a pretend store.
function PlayerData.useStore(to: Store?)
	store = to
end

-- Connects to Roblox's data store and starts the regular saves. Called once, by the shop service.
function PlayerData.start()
	local ok, result = pcall(function(): DataStore
		return DataStoreService:GetDataStore(if RunService:IsStudio() then STUDIO_STORE_NAME else STORE_NAME)
	end)
	if ok then
		local dataStore = result :: DataStore
		store = {
			get = function(k: string): unknown
				return (dataStore:GetAsync(k))
			end,
			update = function(k: string, userId: number, change: (unknown) -> unknown)
				dataStore:UpdateAsync(k, function(stored: unknown): (unknown, { number }?)
					local wanted = change(stored)
					if wanted == nil then
						return nil
					end
					return wanted, { userId }
				end)
			end,
		}
	else
		warn("Threes: no data store here, so nothing will be saved (" .. tostring(result) .. ")")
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
		local deadline = os.clock() + SHUTDOWN_SECONDS
		while waiting > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerData
