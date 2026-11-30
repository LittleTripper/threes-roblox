--!strict
--[[
	Shop — the wardrobe as the player uses it.

	Ties together what you own (the profile the server sends), what the shop
	sells (Catalog), the screen (ShopGui) and the room (Showroom). Every request
	to buy or wear goes to the server; nothing here changes what you own.
]]

local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared:WaitForChild("Catalog"))
local Types = require(shared:WaitForChild("Types"))

local ShopGui = require(script.ShopGui)
local Showroom = require(script.Showroom)

type Item = Types.Item
type Profile = Types.Profile
type ProfileNote = Types.ProfileNote

local remotes = shared:WaitForChild("Remotes")
local WardrobeRemote = remotes:WaitForChild("Wardrobe") :: RemoteEvent
local ProfileRemote = remotes:WaitForChild("Profile") :: RemoteEvent

local CHIPS_TAB = "chips"
local TABS = {
	{ key = Catalog.CHARACTER, text = "CHARACTERS" },
	{ key = Catalog.AURA, text = "AURAS" },
	{ key = Catalog.HAT, text = "HATS" },
	{ key = Catalog.WIN, text = "WIN MOMENTS" },
	{ key = CHIPS_TAB, text = "CHIPS" },
}
local KIND_HINT: { [string]: string } = {
	[Catalog.CHARACTER] = "who you are at the card table",
	[Catalog.AURA] = "a glow that follows you",
	[Catalog.HAT] = "for your own avatar",
	[Catalog.WIN] = "plays over the table when you win",
	[CHIPS_TAB] = "play a game to earn chips, or top up",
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
local profile: Profile = { chips = 0, owned = {}, wearing = {}, receipts = {} }
local isOpen = false
local tab: string = Catalog.CHARACTER
local selected: string? = nil -- an item id, or a chip pack's product id as a string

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

local function tagFor(item: Item): (string, Color3)
	if profile.wearing[item.kind] == item.id then
		return "WEARING", ShopGui.GOLD
	elseif profile.owned[item.id] then
		return "OWNED", ShopGui.MUTED
	end
	return tostring(item.price), ShopGui.CREAM
end

local function showCards()
	local cards: { ShopGui.Card } = {}
	if tab == CHIPS_TAB then
		for _, pack in ipairs(Catalog.CHIP_PACKS) do
			table.insert(cards, {
				id = tostring(pack.product),
				title = pack.name,
				tag = ("%d for R$ %d"):format(pack.chips, pack.robux),
				tagColor = ShopGui.CREAM,
				swatch = ShopGui.GOLD,
			})
		end
	else
		for _, item in ipairs(Catalog.ofKind(tab)) do
			local tag, color = tagFor(item)
			table.insert(cards, {
				id = item.id,
				title = item.name,
				tag = tag,
				tagColor = color,
				swatch = SWATCH[item.id] or (item.tint and item.tint.fur) or ShopGui.GOLD,
			})
		end
	end
	ShopGui.setCards(cards)
	ShopGui.selectCard(selected)
end

-- Says what you are looking at and what the big button will do.
local function showFocus()
	local id = selected
	local item = if id then Catalog.item(id) else nil
	local pack = if id and tab == CHIPS_TAB then Catalog.pack(tonumber(id) or 0) else nil
	if pack then
		ShopGui.setFocus(("%d chips"):format(pack.chips), "", ("R$ %d"):format(pack.robux), true)
	elseif not item then
		local title = if tab == CHIPS_TAB then "Chips" else ""
		ShopGui.setFocus(title, KIND_HINT[tab] or "", "", false)
	elseif profile.wearing[item.kind] == item.id then
		ShopGui.setFocus(item.name, "you are wearing this", "TAKE OFF", false)
	elseif profile.owned[item.id] then
		ShopGui.setFocus(item.name, KIND_HINT[item.kind] or "", "WEAR", true)
	elseif profile.chips >= item.price then
		ShopGui.setFocus(item.name, KIND_HINT[item.kind] or "", ("BUY  %d"):format(item.price), true)
	else
		local short = item.price - profile.chips
		ShopGui.setFocus(item.name, ("%d more chips needed"):format(short), "GET CHIPS", false)
	end
end

local function openTab(key: string)
	tab = key
	selected = nil
	ShopGui.selectTab(key)
	showCards()
	showFocus()
	if key ~= CHIPS_TAB then
		Showroom.showKind(key)
		Showroom.showWearing(profile.wearing)
	end
end

ShopGui.onTab = openTab

local function pick(id: string)
	selected = id
	ShopGui.selectCard(id)
	showFocus()
	local item = Catalog.item(id)
	if item and tab ~= CHIPS_TAB then
		Showroom.showItem(item, profile.wearing)
	end
end

ShopGui.onCard = pick
Showroom.onCharacterTapped = pick

ShopGui.onAction = function()
	local id = selected
	if not id then
		return
	end
	if tab == CHIPS_TAB then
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
	if profile.wearing[item.kind] == item.id then
		WardrobeRemote:FireServer("wear", item.kind, nil)
	elseif profile.owned[item.id] then
		WardrobeRemote:FireServer("wear", item.kind, item.id)
	elseif profile.chips >= item.price then
		WardrobeRemote:FireServer("buy", item.id)
	else
		openTab(CHIPS_TAB)
	end
end

function Shop.open()
	if isOpen or player:GetAttribute("AtTable") then
		return
	end
	isOpen = true
	setControls(false)
	ShopGui.cut(function()
		if not Showroom.open() then
			isOpen = false
			setControls(true)
			return
		end
		ShopGui.setOpen(true)
		openTab(Catalog.CHARACTER)
	end)
end

function Shop.close()
	if not isOpen then
		return
	end
	isOpen = false
	ShopGui.cut(function()
		ShopGui.setOpen(false)
		Showroom.close()
		setControls(true)
	end)
end

ShopGui.onOpen = Shop.open
ShopGui.onClose = Shop.close

ProfileRemote.OnClientEvent:Connect(function(newProfile: Profile, note: ProfileNote?)
	profile = newProfile
	ShopGui.setChips(profile.chips)
	if note and note.earned then
		ShopGui.toast(("+%d"):format(note.earned))
	end
	if isOpen then
		showCards()
		showFocus()
		Showroom.showWearing(profile.wearing)
	end
end)

player:GetAttributeChangedSignal("AtTable"):Connect(function()
	ShopGui.setCanOpen(not player:GetAttribute("AtTable"))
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

function Shop.start()
	ShopGui.setTabs(TABS)
	task.spawn(watchStage)
	WardrobeRemote:FireServer("sync")
end

return Shop
