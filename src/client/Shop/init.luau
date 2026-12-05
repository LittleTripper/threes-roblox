--!strict
--[[
	Shop — the wardrobe as the player uses it.

	Ties together what you own (the profile the server sends), what the shop
	sells (Catalog), the screen (ShopScreen) and the room (Showroom). Every request
	to buy or wear goes to the server; nothing here changes what you own.

	The state lives here as Vide sources. The screen is described once from them
	and follows every change by itself; this module never touches a GUI object.
]]

local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared:WaitForChild("Catalog"))
local Types = require(shared:WaitForChild("Types"))
local Vide = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Vide"))

local ItemCard = require(script.ItemCard)
local Purse = require(script.Purse)
local ShopScreen = require(script.ShopScreen)
local Showroom = require(script.Showroom)
local Practice = require(script.Parent.Practice)
local Tour = require(script.Parent.Tour)
local Sfx = require(script.Parent.Ui.Sfx)
local Theme = require(script.Parent.Ui.Theme)

local source = Vide.source

type Card = ItemCard.Card
type Item = Types.Item
type Profile = Types.Profile
type ProfileNote = Types.ProfileNote

local remotes = shared:WaitForChild("Remotes")
local WardrobeRemote = remotes:WaitForChild("Wardrobe") :: RemoteEvent
local ProfileRemote = remotes:WaitForChild("Profile") :: RemoteEvent

local CUT_SECONDS = 0.22 -- the screen is black this long either side of the camera's jump
local DENY_THEN_CHIPS_SECONDS = 0.45 -- after the "no" shake, the chips tab opens
local ARRIVAL_WAIT_SECONDS = 20 -- how long to wait for the intro and the profile before giving up
local OFFER_AFTER_ARRIVAL_SECONDS = 1.2 -- a moment to see the square before the daily reward appears
local CHIPS_TAB = "chips"
local TABS = {
	{ key = Catalog.CHARACTER, text = "ANIMAL" },
	{ key = Catalog.FUR, text = "FUR" },
	{ key = Catalog.PATTERN, text = "MARKS" },
	{ key = Catalog.EYES, text = "EYES" },
	{ key = Catalog.MOUTH, text = "MOUTH" },
	{ key = Catalog.TOP, text = "TOP" },
	{ key = Catalog.NECK, text = "NECK" },
	{ key = Catalog.HAT, text = "HATS" },
	{ key = Catalog.AURA, text = "AURAS" },
	{ key = Catalog.WIN, text = "WINS" },
	{ key = CHIPS_TAB, text = "CHIPS" },
}
local KIND_HINT: { [string]: string } = {
	[Catalog.CHARACTER] = "Who you are, everywhere.",
	[Catalog.FUR] = "The colour of your fur.",
	[Catalog.PATTERN] = "Markings on your head.",
	[Catalog.EYES] = "Your eyes.",
	[Catalog.MOUTH] = "Your mouth.",
	[Catalog.TOP] = "What you wear.",
	[Catalog.NECK] = "A scarf or a bow tie.",
	[Catalog.AURA] = "A glow that follows you.",
	[Catalog.HAT] = "On your head, everywhere.",
	[Catalog.WIN] = "Plays over the table when you win.",
	[CHIPS_TAB] = "Play a game to earn chips, or top up here.",
}
-- one colour per item, for its card
local SWATCH: { [string]: Color3 } = {
	mittens = Color3.fromRGB(232, 226, 214),
	rusty = Color3.fromRGB(214, 110, 44),
	clover = Color3.fromRGB(240, 200, 210),
	bruno = Color3.fromRGB(122, 82, 54),
	ember = Color3.fromRGB(255, 150, 70),
	frost = Color3.fromRGB(150, 210, 255),
	lucky = Color3.fromRGB(110, 230, 120),
	midnight = Color3.fromRGB(110, 80, 190),
	royal = Color3.fromRGB(255, 220, 130),
	fullhouse = Color3.fromRGB(244, 234, 210),
	highroller = Color3.fromRGB(232, 196, 110),
	party = Color3.fromRGB(58, 150, 150),
	tophat = Color3.fromRGB(40, 36, 44),
	dealer = Color3.fromRGB(46, 140, 110),
	crown = Color3.fromRGB(226, 184, 84),
	confetti = Color3.fromRGB(214, 70, 80),
	fireworks = Color3.fromRGB(120, 190, 255),
	goldrain = Color3.fromRGB(255, 226, 140),
}

local Shop = {}

local player = Players.LocalPlayer

-- What the screen shows. The screen reads these; only this module writes them.
local profile =
	source({ chips = 0, owned = {}, wearing = {}, receipts = {}, daily = { day = 0, streak = 0 } } :: Profile)
local isOpen = source(false)
local tab = source(Catalog.CHARACTER :: string)
local selected = source(nil :: string?) -- an item id, or a chip pack's product id as a string
local atTable = source(player:GetAttribute("AtTable") == true)
local covered = source(false) -- black over everything, for the camera's jump
local rulesOpen = source(false)
local CLAIMED_LINGER_SECONDS = 1.8
local touring = source(false) -- the first-visit tour is playing
local rewardsOpen = source(false)
local musicOn = source(player:GetAttribute("MusicOff") ~= true)
local deal = source(0) -- changes when the row of cards is dealt out again
local denied = source(0) -- changes when something was not allowed
local bought = source(nil :: string?) -- "<item id>#<serial>" for the thing just bought
local earned = source(nil :: Purse.Earned?)
local serial = 0
local gotProfile = false -- the server has sent this player's profile at least once

local function setControls(enabled: boolean)
	GuiService.TouchControlsEnabled = enabled
	local module = player:WaitForChild("PlayerScripts"):FindFirstChild("PlayerModule")
	if module and module:IsA("ModuleScript") then
		pcall(function()
			local controls = (require :: any)(module):GetControls()
			if enabled then
				controls:Enable()
			else
				controls:Disable()
			end
		end)
	end
end

local function tagFor(item: Item, mine: Profile): (string, Color3)
	if mine.wearing[item.kind] == item.id then
		return "WEARING", Theme.gold
	elseif mine.owned[item.id] then
		return "OWNED", Theme.muted
	end
	return if item.price > 0 then tostring(item.price) else "FREE", Theme.cream
end

-- (Plain functions, not Vide.derive: a derive may only be made while a screen is being built.)
local function cards(): { Card }
	local list: { Card } = {}
	local mine = profile()
	local key = tab()
	if key == CHIPS_TAB then
		for _, pack in ipairs(Catalog.CHIP_PACKS) do
			table.insert(list, {
				id = tostring(pack.product),
				title = pack.name,
				tag = ("%d for R$ %d"):format(pack.chips, pack.robux),
				tagColor = Theme.cream,
				swatch = Theme.gold,
				kind = "chips",
			})
		end
	else
		for _, item in ipairs(Catalog.ofKind(key)) do
			local tag, color = tagFor(item, mine)
			table.insert(list, {
				id = item.id,
				title = item.name,
				tag = tag,
				tagColor = color,
				swatch = SWATCH[item.id] or item.color or (item.tint and item.tint.fur) or Theme.gold,
				kind = item.kind,
			})
		end
	end
	return list
end

-- What you are looking at and what the big button will do.
local function focus(): ShopScreen.Focus
	local id = selected()
	local key = tab()
	local mine = profile()
	local item = if id then Catalog.item(id) else nil
	local pack = if id and key == CHIPS_TAB then Catalog.pack(tonumber(id) or 0) else nil
	if pack then
		return {
			name = ("%d chips"):format(pack.chips),
			detail = "",
			action = ("R$ %d"):format(pack.robux),
			strong = true,
		}
	elseif not item then
		local title = if key == CHIPS_TAB then "Chips" else ""
		return { name = title, detail = KIND_HINT[key] or "", action = "", strong = false }
	elseif mine.wearing[item.kind] == item.id then
		return { name = item.name, detail = "You are wearing this.", action = "TAKE OFF", strong = false }
	elseif mine.owned[item.id] then
		return { name = item.name, detail = KIND_HINT[item.kind] or "", action = "WEAR", strong = true }
	elseif mine.chips >= item.price then
		return {
			name = item.name,
			detail = KIND_HINT[item.kind] or "",
			action = ("BUY  %d"):format(item.price),
			strong = true,
		}
	end
	local short = item.price - mine.chips
	return { name = item.name, detail = ("You need %d more chips."):format(short), action = "GET CHIPS", strong = false }
end

-- Is today's daily reward still to be claimed?
local function dailyWaiting(): boolean
	local streak = Catalog.dailyOffer(profile().daily, Catalog.dayOf(workspace:GetServerTimeNow()))
	return streak ~= nil
end

local function deny()
	denied(denied() + 1)
	Sfx.play("deny")
end

local function openTab(key: string)
	tab(key)
	selected(nil)
	deal(deal() + 1)
	if key ~= CHIPS_TAB then
		Showroom.showKind(key)
		Showroom.showWearing(profile().wearing)
	end
end

local function pick(id: string)
	selected(id)
	local item = Catalog.item(id)
	if item and tab() ~= CHIPS_TAB then
		Showroom.showItem(item, profile().wearing)
	end
end

local function act()
	local id = selected()
	if not id then
		return
	end
	if tab() == CHIPS_TAB then
		local product = tonumber(id)
		if product then
			MarketplaceService:PromptProductPurchase(player, product)
		end
		return
	end
	local item = Catalog.item(id)
	if not item then
		return
	end
	local mine = profile()
	if mine.wearing[item.kind] == item.id then
		WardrobeRemote:FireServer("wear", item.kind, nil)
	elseif mine.owned[item.id] then
		WardrobeRemote:FireServer("wear", item.kind, item.id)
	elseif mine.chips >= item.price then
		WardrobeRemote:FireServer("buy", item.id)
	else
		-- a "no" you can feel, then the way to fix it
		deny()
		task.delay(DENY_THEN_CHIPS_SECONDS, function()
			if isOpen() and selected() == id then
				openTab(CHIPS_TAB)
			end
		end)
	end
end

-- Runs `during` behind a black screen, so the camera's jump is never seen.
local function cut(during: () -> ())
	covered(true)
	task.wait(CUT_SECONDS)
	during()
	task.wait(0.05)
	covered(false)
end

local busy = false -- a cut is under way

function Shop.open()
	if isOpen() or busy or atTable() then
		return
	end
	busy = true
	rulesOpen(false)
	rewardsOpen(false)
	setControls(false)
	Sfx.play("whoosh")
	cut(function()
		if Showroom.open() then
			isOpen(true)
			openTab(Catalog.CHARACTER)
		else
			setControls(true)
		end
	end)
	busy = false
end

function Shop.close()
	if not isOpen() or busy then
		return
	end
	busy = true
	Sfx.play("whoosh")
	cut(function()
		isOpen(false)
		Showroom.close()
		setControls(true)
	end)
	busy = false
end

Showroom.onCharacterTapped = pick

ProfileRemote.OnClientEvent:Connect(function(newProfile: Profile, note: ProfileNote?)
	local old = profile()
	profile(newProfile)
	gotProfile = true
	serial += 1
	for id in newProfile.owned do
		if not old.owned[id] and Catalog.item(id) and isOpen() then
			bought(id .. "#" .. serial)
			Sfx.play("coin", { speed = 1.25 })
		end
	end
	if note and note.earned then
		earned({ amount = note.earned, serial = serial })
	end
	if note and note.refused then
		deny()
	end
	if note and note.daily then
		-- the card stays long enough to show the chips arrive, then puts itself away
		task.delay(CLAIMED_LINGER_SECONDS, function()
			rewardsOpen(false)
		end)
	end
	if isOpen() then
		Showroom.showWearing(newProfile.wearing)
	end
end)

player:GetAttributeChangedSignal("AtTable"):Connect(function()
	atTable(player:GetAttribute("AtTable") == true)
	if atTable() then
		rulesOpen(false)
		rewardsOpen(false)
	end
end)

-- Anything else on this client can open or close the shop by setting this on the player
-- (other screens, and tests that cannot tap).
local REQUEST = "ShopRequested"
player:GetAttributeChangedSignal(REQUEST):Connect(function()
	if player:GetAttribute(REQUEST) then
		Shop.open()
	else
		Shop.close()
	end
end)

-- the round stage in the shop opens it too
local function watchStage()
	local lobby = workspace:WaitForChild("ThreesLobby", 30)
	local shopModel = lobby and lobby:WaitForChild("Shop", 30)
	local stage = shopModel and shopModel:WaitForChild("Stage", 30)
	local prompt = stage and stage:WaitForChild("OpenShop", 30)
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Triggered:Connect(Shop.open)
	end
end

-- Once per visit, when the square has appeared and your profile has arrived: if today's
-- reward is waiting, show it.
-- On arrival: the tour for a first visit, then today's reward if it is waiting.
local function arrive()
	local waited = 0
	while not (player:GetAttribute("IntroDone") and gotProfile) and waited < ARRIVAL_WAIT_SECONDS do
		waited += task.wait(0.25)
	end
	if gotProfile and not profile().toured and not atTable() then
		touring(true)
		player:SetAttribute("Onboarding", true) -- from the tour's first frame to the practice game's last
		Tour.run()
		-- then a practice game, so the first thing a new player does is play a hand, guided
		Practice.run()
		player:SetAttribute("Onboarding", nil)
		touring(false)
		WardrobeRemote:FireServer("toured") -- seen or skipped: either way, not shown again
	end
	task.wait(OFFER_AFTER_ARRIVAL_SECONDS)
	if gotProfile and dailyWaiting() and not atTable() and not isOpen() and not rulesOpen() then
		rewardsOpen(true)
	end
end

function Shop.start()
	Vide.mount(function()
		return ShopScreen({
			tabs = TABS,
			chips = function(): number
				return profile().chips
			end,
			open = isOpen,
			tab = tab,
			selected = selected,
			cards = cards,
			focus = focus,
			atTable = atTable,
			touring = touring,
			covered = covered,
			rulesOpen = rulesOpen,
			rewardsOpen = rewardsOpen,
			daily = function(): Types.DailyRecord
				return profile().daily
			end,
			dailyWaiting = dailyWaiting,
			deal = deal,
			denied = denied,
			bought = bought,
			earned = earned,
			onOpen = function()
				task.spawn(Shop.open)
			end,
			onClose = function()
				task.spawn(Shop.close)
			end,
			onTab = function(key: string)
				if key ~= tab() then
					Sfx.play("tab")
					openTab(key)
				end
			end,
			onCard = pick,
			onAction = act,
			onRules = function(open: boolean)
				rewardsOpen(false)
				rulesOpen(open)
			end,
			onPractice = function()
				rulesOpen(false)
				if not touring() and not atTable() then
					touring(true)
					Practice.run()
					touring(false)
				end
			end,
			onRewards = function(open: boolean)
				rulesOpen(false)
				rewardsOpen(open)
			end,
			onClaim = function()
				WardrobeRemote:FireServer("daily")
			end,
			musicOn = musicOn,
			onMusic = function()
				-- ThreesMusic listens for this attribute
				musicOn(not musicOn())
				player:SetAttribute("MusicOff", not musicOn())
			end,
		})
	end, player:WaitForChild("PlayerGui"))
	task.spawn(watchStage)
	WardrobeRemote:FireServer("sync")
	task.spawn(arrive)
end

return Shop
