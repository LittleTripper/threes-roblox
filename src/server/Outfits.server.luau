--!strict
--[[
	Outfits — the fitting room behind the outfit shop.

	Outfit(request, assetId):
		"try", id   wear this catalogue item for the rest of the visit
		"off", id   take it off again
		"reset"     back to the avatar the player arrived in
		"buy", id   ask Roblox to offer the item for sale (Roblox's own prompt)
		"owned", { id, ... }   which of these the player already owns

	and back to the client, Outfit("owned", { id, ... }): ids the player owns (asked
	about, or just bought).

	The client only ever sends a catalogue id. Whether it is a kind of item the shop
	carries is checked here against the catalogue itself, so nobody can be made to wear
	something that is not clothing. What is tried on is not owned and not saved: it
	lasts for this visit only, and comes back after a respawn.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local OutfitList = require(shared.OutfitList)

local OutfitRemote = shared:WaitForChild("Remotes"):WaitForChild("Outfit") :: RemoteEvent

local MIN_REQUEST_GAP = 0.3 -- seconds; faster requests from one player are dropped
local WORN_ATTRIBUTE = "OutfitWorn" -- on the Player: the ids being tried on, comma-separated
local MOST_ASKED = 12 -- ids one "owned" request may ask about

type Fitting = {
	wear: OutfitList.Wear,
	id: number,
}

local lastRequest: { [Player]: number } = {}
local wearing: { [Player]: { Fitting } } = {}
local arrivedIn: { [Player]: HumanoidDescription } = {} -- the avatar each player came with
local kinds: { [number]: OutfitList.Wear } = {} -- how each id the catalogue has been asked about is worn
local notCarried: { [number]: boolean } = {} -- ids that turned out not to be something the shop sells

-- How this catalogue item is worn, or nil if it is not something the shop carries.
local function wearOf(assetId: number): OutfitList.Wear?
	if notCarried[assetId] then
		return nil
	end
	local known = kinds[assetId]
	if known then
		return known
	end
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(assetId, Enum.InfoType.Asset)
	end)
	if not ok or typeof(info) ~= "table" then
		return nil -- could not be looked up: not remembered, so it can be asked again
	end
	local typeId = info.AssetTypeId
	local wear = if typeof(typeId) == "number" then OutfitList.wearOf(typeId) else nil
	if wear then
		kinds[assetId] = wear
	else
		notCarried[assetId] = true
	end
	return wear
end

local owns: { [Player]: { [number]: boolean } } = {} -- what each player is known to own or not

-- Tells the player which of these catalogue ids they own.
local function reportOwned(player: Player, asked: { unknown })
	local known = owns[player] or {}
	owns[player] = known
	local owned: { number } = {}
	for i = 1, math.min(#asked, MOST_ASKED) do
		local id = asked[i]
		if typeof(id) == "number" and id == id and id >= 1 and id % 1 == 0 then
			if known[id] == nil then
				local ok, has = pcall(function()
					return MarketplaceService:PlayerOwnsAsset(player, id)
				end)
				if ok then
					known[id] = has == true
				end
			end
			if known[id] then
				table.insert(owned, id)
			end
		end
	end
	if #owned > 0 and player.Parent then
		OutfitRemote:FireClient(player, "owned", owned)
	end
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function publish(player: Player)
	local ids: { string } = {}
	for _, fitting in ipairs(wearing[player] or {}) do
		table.insert(ids, tostring(fitting.id))
	end
	player:SetAttribute(WORN_ATTRIBUTE, table.concat(ids, ","))
end

-- Dresses the player's avatar in what they arrived in plus everything being tried on.
local function dress(player: Player)
	local humanoid = humanoidOf(player)
	local base = arrivedIn[player]
	if not humanoid or not base then
		return
	end
	local description = base:Clone()
	local accessories = description:GetAccessories(true)
	for _, fitting in ipairs(wearing[player] or {}) do
		local wear = fitting.wear
		if wear.accessory then
			table.insert(accessories, { AssetId = fitting.id, AccessoryType = wear.accessory, IsLayered = false })
		elseif wear.classic == "Shirt" then
			description.Shirt = fitting.id
		elseif wear.classic == "Pants" then
			description.Pants = fitting.id
		end
	end
	description:SetAccessories(accessories, true)
	local ok, problem = pcall(function()
		humanoid:ApplyDescriptionAsync(description)
	end)
	if not ok then
		warn(("Threes: could not dress %s: %s"):format(player.Name, tostring(problem)))
	end
	description:Destroy()
end

local function remember(player: Player, character: Model)
	if arrivedIn[player] then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		local applied = humanoid:GetAppliedDescription()
		if not arrivedIn[player] then
			arrivedIn[player] = applied
		else
			applied:Destroy()
		end
	end
end

local function indexOf(list: { Fitting }, assetId: number): number?
	for i, fitting in ipairs(list) do
		if fitting.id == assetId then
			return i
		end
	end
	return nil
end

local function try(player: Player, assetId: number)
	local list = wearing[player] or {}
	wearing[player] = list
	if indexOf(list, assetId) then
		return
	end
	local wear = wearOf(assetId)
	if not wear then
		return
	end
	-- one shirt and one pair of trousers at a time: a new one replaces the old
	if wear.classic then
		for i = #list, 1, -1 do
			if list[i].wear.classic == wear.classic then
				table.remove(list, i)
			end
		end
	end
	if #list >= OutfitList.MOST_AT_ONCE then
		table.remove(list, 1) -- the oldest makes room
	end
	table.insert(list, { wear = wear, id = assetId })
	publish(player)
	dress(player)
end

local function takeOff(player: Player, assetId: number)
	local list = wearing[player]
	local at = if list then indexOf(list, assetId) else nil
	if list and at then
		table.remove(list, at)
		publish(player)
		dress(player)
	end
end

local function reset(player: Player)
	if wearing[player] and #wearing[player] > 0 then
		wearing[player] = {}
		publish(player)
		dress(player)
	end
end

OutfitRemote.OnServerEvent:Connect(function(player: Player, request: unknown, id: unknown)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < MIN_REQUEST_GAP then
		return
	end
	lastRequest[player] = now
	if request == "reset" then
		reset(player)
		return
	elseif request == "owned" then
		if typeof(id) == "table" then
			reportOwned(player, id :: { unknown })
		end
		return
	end
	if typeof(id) ~= "number" or id ~= id or id < 1 or id % 1 ~= 0 then
		return
	end
	if request == "try" then
		try(player, id)
	elseif request == "off" then
		takeOff(player, id)
	elseif request == "buy" and wearOf(id) then
		MarketplaceService:PromptPurchase(player, id)
	end
end)

local function onPlayer(player: Player)
	player:SetAttribute(WORN_ATTRIBUTE, "")
	player.CharacterAdded:Connect(function(character: Model)
		remember(player, character)
		if wearing[player] and #wearing[player] > 0 then
			dress(player) -- a respawn arrives in the player's own avatar again
		end
	end)
	local character = player.Character
	if character then
		remember(player, character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayer, player)
end

-- Something bought through the shop's prompt is owned from that moment.
MarketplaceService.PromptPurchaseFinished:Connect(function(player: Player, assetId: number, bought: boolean)
	if bought then
		local known = owns[player] or {}
		owns[player] = known
		known[assetId] = true
		OutfitRemote:FireClient(player, "owned", { assetId })
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	lastRequest[player] = nil
	wearing[player] = nil
	owns[player] = nil
	local base = arrivedIn[player]
	if base then
		base:Destroy()
		arrivedIn[player] = nil
	end
end)
