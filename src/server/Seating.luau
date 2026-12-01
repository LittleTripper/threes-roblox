--!strict
--[[
	Seating — who sits where at a table, what they look like there, and what each
	seat is told.

	ThreesGameService owns the tables and runs the games; these are the parts of that
	job that only read a table and show it: the message each player gets, the animal
	that sits in for a player wearing a character, the chairs' prompts and the lamps.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared.Catalog)
local Looks = require(shared.Looks)
local Rules = require(shared.ThreesRules)
local Types = require(shared.Types)

local DoorLamps = require(script.Parent.DoorLamps)
local PlayerData = require(script.Parent.PlayerData)

type GameState = Types.GameState
type GameEvent = Types.GameEvent
type SeatInfo = Types.SeatInfo
type TableMeta = Types.TableMeta

local State = shared:WaitForChild("Remotes"):WaitForChild("State") :: RemoteEvent
local template = ServerStorage:WaitForChild("ThreesTableTemplate") :: Model

export type SeatRecord = {
	part: Seat,
	prompt: ProximityPrompt,
	bot: Model,
	botName: string,
	player: Player?,
	ready: boolean,
	skin: Model?, -- the animal sitting in for a player who wears a character
	skinId: string?,
}

export type GameTable = {
	index: number,
	model: Model,
	storage: Folder, -- where this table's animals wait while they are not playing
	seats: { SeatRecord },
	state: GameState?,
	houseFills: boolean, -- the next game gives empty seats to the house animals
	perks: boolean, -- perks (see Perks) may be used at this table
	dealPending: boolean, -- a deal-anyway timer is running (see dealAnywayLater)
	token: {}?, -- identity of the running game; replaced or cleared to stop its loop
}

local Seating = {}

----------------------------------------------------------------------
-- what everyone at the table is told
----------------------------------------------------------------------

function Seating.seatName(seat: SeatRecord): string
	local player = seat.player
	return if player then player.DisplayName else seat.botName
end

-- Is one of the house animals playing seat p in the game now running?
function Seating.housePlays(T: GameTable, p: number): boolean
	local state = T.state
	return state ~= nil and T.seats[p].player == nil and not state.absent[p]
end

function Seating.describeSeats(T: GameTable): ({ SeatInfo }, { string })
	local list: { SeatInfo }, names: { string } = {}, {}
	for p, seat in ipairs(T.seats) do
		local empty = seat.player == nil and not Seating.housePlays(T, p)
		-- a chair nobody is playing has no name to show over it
		names[p] = if empty then "" else Seating.seatName(seat)
		list[p] = {
			name = Seating.seatName(seat),
			isBot = seat.player == nil,
			empty = empty,
			ready = seat.ready,
			vip = seat.player ~= nil and seat.player:GetAttribute("Vip") == true,
		}
	end
	return list, names
end

function Seating.sendTo(T: GameTable, p: number, events: { GameEvent }?)
	local player = T.seats[p].player
	if not player then
		return
	end
	local seats, names = Seating.describeSeats(T)
	local visible: { GameEvent } = {}
	for _, event in ipairs(events or {}) do
		table.insert(visible, Rules.redactEvent(event, p))
	end
	local state = T.state
	local meta: TableMeta = {
		tableName = T.model.Name,
		seat = p,
		waiting = state == nil,
		seats = seats,
		houseFills = T.houseFills,
		perks = T.perks,
	}
	State:FireClient(player, if state then Rules.viewFor(state, p) else nil, visible, names, meta)
end

function Seating.broadcast(T: GameTable, events: { GameEvent }?)
	for _, event in ipairs(events or {}) do
		if event.type == "win" then
			-- the winner's own win moment plays for everyone at the table
			local winner = T.seats[event.player].player
			local profile = winner and PlayerData.get(winner)
			T.model:SetAttribute("WinMoment", profile and profile.wearing[Catalog.WIN])
		end
	end
	for p = 1, #T.seats do
		Seating.sendTo(T, p, events)
	end
end

-- Whether cards are in play. A finished game still lies on the table until someone clears it,
-- but it no longer keeps anyone from sitting down.
function Seating.inPlay(T: GameTable): boolean
	local state = T.state
	return state ~= nil and (state.phase :: Types.Phase) ~= "over"
end

-- A player who wears a character sits as that animal: it takes their chair and their own
-- avatar is hidden. Everyone else's client then brings it to life like any house animal.
function Seating.dressSeat(T: GameTable, p: number, seat: SeatRecord)
	local player = seat.player
	local profile = player and PlayerData.get(player)
	local wornId = profile and profile.wearing[Catalog.CHARACTER]
	local item = if wornId then Catalog.item(wornId) else nil
	local source = if item and item.bot then template:FindFirstChild("Bot" .. item.bot) else nil
	local wanted = if item and source then item.id else nil
	if seat.skinId ~= wanted then
		if seat.skin then
			seat.skin:Destroy()
		end
		seat.skin, seat.skinId = nil, wanted
		if source and source:IsA("Model") then
			local skin = source:Clone()
			skin.Name = "Bot" .. p
			Looks.tint(skin, if item then item.tint else nil)
			skin:PivotTo(seat.bot:GetPivot())
			if profile then
				Looks.dressAnimal(skin, profile.wearing) -- their hat and aura come to the table too
			end
			skin.Parent = T.model
			seat.skin = skin
		end
	end
	local character = player and player.Character
	if character then
		Looks.setHidden(character, wanted ~= nil)
	end
end

-- The animals sit at the table only while they are playing. The lamps over the room's
-- door show how many friends are inside.
function Seating.refreshSeats(T: GameTable)
	local taken: { boolean } = {}
	for p, seat in ipairs(T.seats) do
		local botPlays = Seating.housePlays(T, p)
		Seating.dressSeat(T, p, seat)
		seat.bot.Parent = if botPlays then T.model else T.storage
		seat.part.Disabled = botPlays and Seating.inPlay(T)
		seat.prompt.Enabled = seat.player == nil and not Seating.inPlay(T)
		taken[p] = seat.player ~= nil
	end
	DoorLamps.show(T.index, taken)
end

function Seating.humanCount(T: GameTable): number
	local count = 0
	for _, seat in ipairs(T.seats) do
		if seat.player then
			count += 1
		end
	end
	return count
end

return Seating
