--!strict
--[[
	ThreesShopService — the wardrobe's counter.

	Loads each player's profile, answers "buy" and "wear" requests, pays out
	Robux purchases, and keeps every avatar dressed in what its player wears.
	The client only ever sends an item id; what it costs and whether it is
	allowed is decided here.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared.Catalog)
local Looks = require(shared.Looks)
local Types = require(shared.Types)

local PlayerData = require(script.Parent.PlayerData)

type Profile = Types.Profile
type ProfileNote = Types.ProfileNote

local remotes = shared:WaitForChild("Remotes")
local WardrobeRemote = remotes:WaitForChild("Wardrobe") :: RemoteEvent
local ProfileRemote = remotes:WaitForChild("Profile") :: RemoteEvent

local STUDIO_TEST_CHIPS = 2000 -- test sessions in Studio start rich so the shop can be tried
local MIN_REQUEST_GAP = 0.2 -- seconds; faster requests from one player are dropped

local lastRequest: { [Player]: number } = {}

local function dress(player: Player)
	local character = player.Character
	local profile = PlayerData.get(player)
	if character and profile then
		Looks.dress(character, profile.wearing)
	end
end

PlayerData.onChanged(function(player: Player, profile: Profile, note: ProfileNote?)
	ProfileRemote:FireClient(player, profile, note)
	dress(player)
end)

-- Wardrobe(kind, a, b):  "buy", itemId  |  "wear", itemKind, itemId or nil  |  "daily"  |  "toured"  |  "sync"
WardrobeRemote.OnServerEvent:Connect(function(player: Player, request: unknown, a: unknown, b: unknown)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < MIN_REQUEST_GAP then
		return
	end
	lastRequest[player] = now

	local refused: string? = nil
	if request == "buy" and typeof(a) == "string" then
		refused = PlayerData.buy(player, a)
	elseif request == "wear" and typeof(a) == "string" and (b == nil or typeof(b) == "string") then
		refused = PlayerData.wear(player, a, b :: string?)
	elseif request == "daily" then
		refused = PlayerData.claimDaily(player)
	elseif request == "toured" then
		PlayerData.markToured(player)
	elseif request == "sync" then
		local profile = PlayerData.get(player)
		if profile then
			ProfileRemote:FireClient(player, profile, nil)
		end
	end
	if refused then
		local profile = PlayerData.get(player)
		if profile then
			ProfileRemote:FireClient(player, profile, { refused = refused })
		end
	end
end)

MarketplaceService.ProcessReceipt = function(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local pack = Catalog.pack(receipt.ProductId)
	if not player or not pack then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if PlayerData.grantPurchase(player, tostring(receipt.PurchaseId), pack.chips) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

local function welcome(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		-- wait for the avatar's own look to finish loading before dressing it
		if not player:HasAppearanceLoaded() then
			player.CharacterAppearanceLoaded:Wait()
		end
		if character.Parent then
			dress(player)
		end
	end)
	PlayerData.load(player)
	if RunService:IsStudio() then
		PlayerData.addChips(player, STUDIO_TEST_CHIPS, nil)
	end
end

PlayerData.start()
PlayerData.dailyWithoutSaving = RunService:IsStudio() -- so the daily reward can be tried in Studio

Players.PlayerAdded:Connect(welcome)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(welcome, player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	lastRequest[player] = nil
	PlayerData.release(player)
end)
