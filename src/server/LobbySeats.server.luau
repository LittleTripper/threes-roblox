--!strict
--[[
	LobbySeats — sitting on the benches and armchairs around the lobby.

	Those seats do not grab a player who brushes past (their animal would be sat down
	without asking). Each carries a "Sit" prompt
	(built by the lobby builder's Kit.seat) and this script sits you down when you
	use it. Card-table seats are not these: ThreesGameService looks after those.
]]

local SIT_PROMPT = "SitHere" -- the same name Kit.SIT_PROMPT gives the prompt in the builder

local function watch(item: Instance)
	if not (item:IsA("ProximityPrompt") and item.Name == SIT_PROMPT) then
		return
	end
	local seat = item.Parent
	if not (seat and seat:IsA("Seat")) then
		return
	end
	item.Triggered:Connect(function(player: Player)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and seat.Occupant == nil and humanoid.SeatPart == nil then
			seat:Sit(humanoid)
		end
	end)
	-- no prompt while someone is sitting there
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		item.Enabled = seat.Occupant == nil
	end)
end

local lobby = workspace:WaitForChild("ThreesLobby")
for _, item in ipairs(lobby:GetDescendants()) do
	watch(item)
end
lobby.DescendantAdded:Connect(watch)
