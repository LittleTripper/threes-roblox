--!strict
--[[
	DoorLamps — the four small lamps over each card room's door. One lights for
	every friend sitting inside, so from the hall you can see where people are
	and which rooms have a free seat.

	The lamps are built with the club (see ThreesLobbyBuilder, Rooms): each room
	model carries a Table attribute and a DoorPips model holding Pip1..Pip4.
]]

local LOBBY_NAME = "ThreesLobby"
local LIT = Color3.fromRGB(255, 226, 190)
local UNLIT = Color3.fromRGB(70, 56, 40)

local DoorLamps = {}

local function lampsFor(tableIndex: number): Instance?
	local lobby = workspace:FindFirstChild(LOBBY_NAME)
	if not lobby then
		return nil
	end
	for _, room in lobby:GetChildren() do
		if room:GetAttribute("Table") == tableIndex then
			return room:FindFirstChild("DoorPips")
		end
	end
	return nil
end

-- taken[p] says whether a player is sitting in seat p of that table.
function DoorLamps.show(tableIndex: number, taken: { boolean })
	local lamps = lampsFor(tableIndex)
	if not lamps then
		return -- a place without the club still plays
	end
	for p, isTaken in ipairs(taken) do
		local lamp = lamps:FindFirstChild("Pip" .. p)
		if lamp and lamp:IsA("BasePart") then
			lamp.Material = if isTaken then Enum.Material.Neon else Enum.Material.SmoothPlastic
			lamp.Color = if isTaken then LIT else UNLIT
		end
	end
end

return DoorLamps
