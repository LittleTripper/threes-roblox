--!strict
--[[
	TablePerks — the server's side of Perks: who is a VIP, and peeking.

	VIP is a game pass looked up once per visit (and again when Roblox says a pass was
	just bought). Peeking is paid for in chips and counted per game, so it cannot be
	done twice however the request is sent.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Perks = require(shared.Perks)
local Types = require(shared.Types)

local PlayerData = require(script.Parent.PlayerData)

type Card = Types.Card
type GameState = Types.GameState

local VIP_ATTRIBUTE = "Vip" -- on the Player, for the client to show

local TablePerks = {}

local vip: { [Player]: boolean } = {}
-- peeks made in each game, by seat; a finished game's count goes when the game does
local peeks: { [GameState]: { [number]: number } } = setmetatable({}, { __mode = "k" }) :: any

local function lookUp(player: Player)
	local id = Perks.VIP_PASS_ID
	if id == 0 then
		return
	end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
	end)
	if ok and owns and player.Parent then
		vip[player] = true
		player:SetAttribute(VIP_ATTRIBUTE, true)
	end
end

function TablePerks.isVip(player: Player): boolean
	return vip[player] == true
end

-- What a game's pay comes to for this player.
function TablePerks.pay(player: Player, chips: number): number
	return if TablePerks.isVip(player) then chips * Perks.VIP_PAY_MULTIPLIER else chips
end

-- Lets seat p's player look at one of their own face-down cards. Returns the card, or
-- nil and why not: "PerksOff", "NoSuchCard", "PeekUsed", "NoChips".
function TablePerks.peek(state: GameState, perksOn: boolean, p: number, player: Player, slot: number): (Card?, string?)
	if not perksOn then
		return nil, "PerksOff"
	end
	local seat = state.players[p]
	local found = if state.phase == "play" and seat then seat.downs[slot] else nil
	if typeof(found) ~= "table" then
		return nil, "NoSuchCard"
	end
	local card: Card = found
	local made = peeks[state]
	if not made then
		made = {}
		peeks[state] = made
	end
	if (made[p] or 0) >= Perks.PEEKS_PER_GAME then
		return nil, "PeekUsed"
	end
	if not PlayerData.spendChips(player, Perks.PEEK_PRICE) then
		return nil, "NoChips"
	end
	made[p] = (made[p] or 0) + 1
	return card, nil
end

function TablePerks.start()
	Players.PlayerAdded:Connect(lookUp)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(lookUp, player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		vip[player] = nil
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, bought: boolean)
		if bought and passId == Perks.VIP_PASS_ID and passId ~= 0 then
			vip[player] = true
			player:SetAttribute(VIP_ATTRIBUTE, true)
		end
	end)
end

return TablePerks
