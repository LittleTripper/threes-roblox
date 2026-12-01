--!strict
--[[
	Tests for PlayerData: loading, saving and Robux purchases, against a pretend store.

		local report = require(game.ServerStorage.ThreesTests.PlayerDataTests:Clone())()
		print(report.passed, report.failed, report.failures)

	Run from the Studio command bar. Nothing here touches Roblox's real data stores, so it
	runs with "Studio Access to API Services" off. Each test loads its own copy of
	PlayerData, because the module keeps its sessions to itself. Expect "loading failed"
	and "saving failed" warnings in the output: the tests cause them on purpose.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared.Catalog)

export type Report = {
	passed: number,
	failed: number,
	failures: { string },
}

type Change = (stored: unknown) -> unknown

-- A store kept in a table, which can be told to fail or to be slow.
type PretendStore = {
	data: { [string]: any },
	getsToFail: number,
	updatesToFail: number,
	updateSeconds: number,
	writes: number,
	writing: number,
	mostAtOnce: number,
	get: (key: string) -> unknown,
	update: (key: string, userId: number, change: Change) -> (),
}

local function pretendStore(): PretendStore
	local store = {
		data = {},
		getsToFail = 0,
		updatesToFail = 0,
		updateSeconds = 0,
		writes = 0,
		writing = 0,
		mostAtOnce = 0,
	} :: PretendStore
	store.get = function(key: string): unknown
		if store.getsToFail > 0 then
			store.getsToFail -= 1
			error("pretend read failure")
		end
		return store.data[key]
	end
	store.update = function(key: string, _userId: number, change: Change)
		store.writing += 1
		store.mostAtOnce = math.max(store.mostAtOnce, store.writing)
		if store.updateSeconds > 0 then
			task.wait(store.updateSeconds)
		end
		store.writing -= 1
		if store.updatesToFail > 0 then
			store.updatesToFail -= 1
			error("pretend write failure")
		end
		local wanted = change(store.data[key])
		if wanted ~= nil then
			store.data[key] = wanted
			store.writes += 1
		end
	end
	return store
end

local USER_ID = 7
local KEY = "player_" .. USER_ID

-- Stands in for a Player: PlayerData only reads these three things.
local function pretendPlayer(): any
	return { UserId = USER_ID, Name = "Tester", Parent = workspace }
end

local source = ServerScriptService:WaitForChild("PlayerData")

-- A copy of PlayerData with nothing loaded, wired to `store`, with short waits.
local function freshData(store: PretendStore?): any
	local data = (require :: any)(source:Clone())
	data.RETRY_SECONDS = 0
	data.RELOAD_SECONDS = 0.05
	data.useStore(store)
	return data
end

local function cheapest(kind: string): (string, number)
	local id, price = "", math.huge
	for _, item in ipairs(Catalog.ofKind(kind)) do
		if item.price < price then
			id, price = item.id, item.price
		end
	end
	return id, price
end

return function(): Report
	local report: Report = { passed = 0, failed = 0, failures = {} }

	local function test(name: string, fn: () -> ())
		local ok, err = pcall(fn :: () -> ...any)
		if ok then
			report.passed += 1
		else
			report.failed += 1
			table.insert(report.failures, name .. ": " .. tostring(err))
		end
	end

	local function expect(condition: any, message: string?)
		if not condition then
			error(message or "expectation failed", 2)
		end
	end

	local hat, hatPrice = cheapest(Catalog.HAT)
	local START = Catalog.STARTING_CHIPS

	------------------------------------------------------------------
	-- loading and saving
	------------------------------------------------------------------

	test("a new player starts with the starting chips and can be saved", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		expect(data.get(player).chips == START, "starting chips")
		data.addChips(player, 20)
		expect(data.save(player) == true, "save reports success")
		expect(store.data[KEY].chips == START + 20, "chips stored")
		expect(store.data[KEY].version == 1, "first save is version 1")
	end)

	test("chips can be spent, but never more than are held", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		expect(data.spendChips(player, 1) == false, "nothing to spend before the profile is loaded")
		data.load(player)
		expect(data.spendChips(player, START + 1) == false, "more than held is refused")
		expect(data.get(player).chips == START, "a refused spend takes nothing")
		expect(data.spendChips(player, -5) == false, "a negative spend is refused")
		expect(data.spendChips(player, START) == true, "exactly what is held can be spent")
		expect(data.get(player).chips == 0, "and leaves nothing")
	end)

	test("what one visit saves, the next visit loads", function()
		local store = pretendStore()
		local first, player = freshData(store), pretendPlayer()
		first.load(player)
		first.addChips(player, 500)
		expect(first.buy(player, hat) == nil, "bought a hat")
		first.release(player)
		expect(first.get(player) == nil, "forgotten after leaving")

		local second = freshData(store)
		second.load(player)
		local profile = second.get(player)
		expect(profile.chips == START + 500 - hatPrice, "chips came back")
		expect(profile.owned[hat] == true, "hat still owned")
		expect(profile.wearing[Catalog.HAT] == hat, "hat still worn")
	end)

	test("stored rubbish is dropped, not trusted", function()
		local store = pretendStore()
		local owned: { [any]: any } = { [hat] = true, no_such_item = true, [12] = true }
		local receipts: { any } = { "a", 5, "b" }
		store.data[KEY] = {
			chips = -50.7,
			owned = owned,
			wearing = { [Catalog.HAT] = hat, [Catalog.AURA] = "royal", nonsense = "x" },
			receipts = receipts,
			daily = { day = "yesterday", streak = 99 },
		}
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		local profile = data.get(player)
		expect(profile.chips == 0, "chips cannot be negative")
		expect(profile.owned[hat] == true and profile.owned.no_such_item == nil, "only real items")
		expect(profile.wearing[Catalog.HAT] == hat, "owned hat stays on")
		expect(profile.wearing[Catalog.AURA] == nil, "an aura that is not owned comes off")
		expect(#profile.receipts == 2, "only text receipts")
		expect(profile.daily.day == 0 and profile.daily.streak == 0, "a broken daily record starts over")

		store.data[KEY] = "not a table"
		local again = freshData(store)
		again.load(player)
		expect(again.get(player).chips == START, "a non-table becomes a new profile")
	end)

	test("nothing changed means nothing written", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		expect(data.save(player) == true, "reports stored")
		expect(store.writes == 0, "no write")
	end)

	test("a failed save is tried again by the next save", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		data.addChips(player, 20)
		store.updatesToFail = 1
		expect(data.save(player) == false, "failure reported")
		expect(store.data[KEY] == nil, "nothing stored")
		expect(data.save(player) == true, "second try works")
		expect(store.data[KEY].chips == START + 20, "chips stored")
	end)

	test("a player who leaves while loading gets no session", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		player.Parent = nil
		data.load(player)
		expect(data.get(player) == nil, "no profile")
	end)

	------------------------------------------------------------------
	-- when storage cannot be read
	------------------------------------------------------------------

	test("a profile that fails to load is never saved over the real one", function()
		local store = pretendStore()
		store.data[KEY] = { version = 3, chips = 900, owned = {}, wearing = {}, receipts = {} }
		store.getsToFail = 1000
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		expect(data.get(player).chips == START, "plays on a stand-in")
		data.addChips(player, 20)
		expect(data.save(player) == false, "save refused")
		expect(store.data[KEY].chips == 900 and store.writes == 0, "real profile untouched")
		data.release(player)
	end)

	test("the real profile is merged in when it can be read later", function()
		local store = pretendStore()
		store.data[KEY] = { version = 3, chips = 500, owned = { crown = true }, wearing = {}, receipts = { "r1" } }
		store.getsToFail = 3 -- the three tries of load; the next read works
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		data.addChips(player, 20)
		expect(data.buy(player, hat) == nil, "bought a hat on the stand-in")
		local standIn = data.get(player)
		task.wait(0.3)
		local profile = data.get(player)
		expect(profile == standIn, "the same table is still in use")
		expect(profile.chips == 500 + 20 - hatPrice, "earnings and spending carried over: " .. profile.chips)
		expect(profile.owned.crown == true and profile.owned[hat] == true, "both sets of items owned")
		expect(profile.receipts[1] == "r1", "receipts are the real ones")
		expect(data.save(player) == true, "now it can be saved")
		expect(store.data[KEY].version == 4, "and it follows the real profile's version")
		data.release(player)
	end)

	------------------------------------------------------------------
	-- two writers
	------------------------------------------------------------------

	test("saves for one player never overlap and the newest wins", function()
		local store = pretendStore()
		store.updateSeconds = 0.15
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		data.addChips(player, 10)
		local firstDone = false
		task.spawn(function()
			data.save(player)
			firstDone = true
		end)
		task.wait() -- the first save is now in the store
		data.addChips(player, 10)
		expect(data.save(player) == true, "second save stored")
		expect(firstDone, "the second waited for the first")
		expect(store.mostAtOnce == 1, "never two at once")
		expect(store.data[KEY].chips == START + 20 and store.data[KEY].version == 2, "newest picture stored last")
	end)

	test("an old copy never overwrites a newer save from another server", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		store.data[KEY] = { version = 5, chips = 999, owned = {}, wearing = {}, receipts = {} }
		data.addChips(player, 20)
		expect(data.save(player) == false, "save refused")
		expect(store.data[KEY].chips == 999, "newer save kept")
		data.addChips(player, 20)
		expect(data.save(player) == false, "and it stays refused")
		expect(store.data[KEY].chips == 999, "newer save still kept")
	end)

	------------------------------------------------------------------
	-- Robux purchases
	------------------------------------------------------------------

	test("a purchase is paid once, however often the receipt comes", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		expect(data.grantPurchase(player, "receipt-1", 500) == true, "granted")
		expect(data.get(player).chips == START + 500, "chips paid")
		expect(store.data[KEY].chips == START + 500, "and stored before saying so")
		expect(data.grantPurchase(player, "receipt-1", 500) == true, "same receipt accepted again")
		expect(data.get(player).chips == START + 500, "but not paid twice")

		local next = freshData(store)
		next.load(player)
		expect(next.grantPurchase(player, "receipt-1", 500) == true, "still known on the next visit")
		expect(next.get(player).chips == START + 500, "and still not paid twice")
	end)

	test("a purchase that cannot be stored is not paid, and can be retried", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		store.updatesToFail = 1
		expect(data.grantPurchase(player, "receipt-2", 500) == false, "not granted")
		expect(data.get(player).chips == START, "chips taken back")
		expect(#data.get(player).receipts == 0, "receipt not kept")
		expect(data.grantPurchase(player, "receipt-2", 500) == true, "Roblox's retry is granted")
		expect(data.get(player).chips == START + 500, "paid once")
	end)

	test("chips from a purchase cannot be spent until it is stored", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		store.updateSeconds = 0.15
		store.updatesToFail = 1
		local granted: boolean? = nil
		task.spawn(function()
			granted = data.grantPurchase(player, "receipt-4", 5000)
		end)
		expect(data.buy(player, "duke") == "wait", "held while the purchase is being stored")
		task.wait(0.3)
		expect(granted == false, "the purchase could not be stored")
		expect(data.get(player).chips == START, "chips are back where they were")
		expect(data.get(player).owned.duke == nil, "nothing was bought with them")
		expect(data.buy(player, hat) == nil, "buying works again afterwards")
	end)

	test("no purchase is paid on a stand-in profile", function()
		local store = pretendStore()
		store.getsToFail = 1000
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		expect(data.grantPurchase(player, "receipt-3", 500) == false, "refused, so Roblox asks again later")
		expect(data.get(player).chips == START, "no chips")
		data.release(player)
	end)

	test("only the newest receipts are kept", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		for i = 1, 45 do
			expect(data.grantPurchase(player, "r" .. i, 1) == true, "granted " .. i)
		end
		local receipts = data.get(player).receipts
		expect(#receipts == 40, "forty kept")
		expect(receipts[1] == "r6" and receipts[40] == "r45", "the oldest dropped")
	end)

	------------------------------------------------------------------
	-- the daily reward
	------------------------------------------------------------------

	test("the daily reward pays once a day and grows with the streak", function()
		local store = pretendStore()
		local data, player = freshData(store), pretendPlayer()
		local day = 20000
		data.today = function(): number
			return day
		end
		data.load(player)
		local pay = Catalog.DAILY_CHIPS
		expect(data.claimDaily(player) == nil, "day 1 claimed")
		expect(data.get(player).chips == START + pay[1], "day 1 pays the first amount")
		expect(data.claimDaily(player) == "claimed", "not twice in a day")
		expect(data.get(player).chips == START + pay[1], "and nothing more is paid")
		day += 1
		expect(data.claimDaily(player) == nil, "day 2 claimed")
		expect(data.get(player).chips == START + pay[1] + pay[2], "day 2 pays the second amount")
		expect(data.get(player).daily.streak == 2, "streak is 2")
		day += 2 -- a day missed
		expect(data.claimDaily(player) == nil, "claimed after a gap")
		expect(data.get(player).daily.streak == 1, "the streak starts over")
		expect(data.get(player).chips == START + pay[1] * 2 + pay[2], "and pays the first amount again")
	end)

	test("a seven-day streak goes round again, and is remembered between visits", function()
		local store = pretendStore()
		local first, player = freshData(store), pretendPlayer()
		local day = 20000
		first.today = function(): number
			return day
		end
		first.load(player)
		local total = START
		for i = 1, 8 do
			expect(first.claimDaily(player) == nil, "claimed day " .. i)
			total += Catalog.DAILY_CHIPS[(i - 1) % #Catalog.DAILY_CHIPS + 1]
			day += 1
		end
		expect(first.get(player).chips == total, "eight days paid 1 to 7 and then 1 again")
		expect(first.get(player).daily.streak == 1, "day 8 is day 1 of a new week")
		first.release(player)

		local second = freshData(store)
		second.today = function(): number
			return day - 1 -- still the last day claimed
		end
		second.load(player)
		expect(second.claimDaily(player) == "claimed", "today's claim is remembered on the next visit")
	end)

	test("the first-visit tour is shown once: having seen it is remembered", function()
		local store = pretendStore()
		local first, player = freshData(store), pretendPlayer()
		first.load(player)
		expect(first.get(player).toured == false, "a new player has not seen it")
		first.markToured(player)
		expect(first.get(player).toured == true, "marked")
		first.release(player)

		local second = freshData(store)
		second.load(player)
		expect(second.get(player).toured == true, "still marked on the next visit")
	end)

	test("a stand-in profile cannot claim the daily reward", function()
		local store = pretendStore()
		store.getsToFail = 1000
		local data, player = freshData(store), pretendPlayer()
		data.load(player)
		expect(data.claimDaily(player) == "later", "refused until the real profile loads")
		expect(data.get(player).chips == START, "no chips")
		data.release(player)
	end)

	------------------------------------------------------------------
	-- buying and wearing
	------------------------------------------------------------------

	test("buying needs the chips and happens once", function()
		local data, player = freshData(pretendStore()), pretendPlayer()
		data.load(player)
		expect(data.buy(player, "duke") == "chips", "too dear")
		expect(data.buy(player, "no_such_item") == "unknown", "unknown item")
		data.addChips(player, 5000)
		expect(data.buy(player, "duke") == nil, "bought")
		local chips = data.get(player).chips
		expect(data.buy(player, "duke") == "owned", "already owned")
		expect(data.get(player).chips == chips, "not charged twice")
		expect(data.get(player).wearing[Catalog.CHARACTER] == "duke", "worn at once")
	end)

	test("wearing needs ownership and the right kind", function()
		local data, player = freshData(pretendStore()), pretendPlayer()
		data.load(player)
		expect(data.wear(player, Catalog.HAT, "crown") == "locked", "not owned")
		expect(data.wear(player, Catalog.AURA, hat) == "unknown", "a hat is not an aura")
		expect(data.wear(player, "shoes", nil) == "unknown", "no such kind")
		data.addChips(player, 5000)
		data.buy(player, hat)
		expect(data.wear(player, Catalog.HAT, nil) == nil, "taken off")
		expect(data.get(player).wearing[Catalog.HAT] == nil, "nothing worn")
		expect(data.wear(player, Catalog.HAT, hat) == nil, "put back on")
	end)

	return report
end
