-- Test helper: plays the local seat automatically so a game can be driven from Studio.
-- Not part of the game and not synced by Rojo. Paste into the command bar on the
-- client during a playtest (or have the assistant inject it); it sets _G.auto.
local R = game:GetService("ReplicatedStorage").Threes.Remotes
local A = { seen = {}, hold = false, holdTurn = true, log = {} }
function A.move(view)
	view = view or A.view
	local me = view.players[view.you]
	if view.mustFlip then
		for slot, has in me.downs do
			if has then
				R.Action:FireServer("flip", slot)
				return
			end
		end
	end
	local legal = {}
	for _, v in view.legalRanks or {} do
		legal[v] = true
	end
	if me.hand and #me.hand > 0 then
		local h = table.clone(me.hand)
		table.sort(h, function(a, b)
			return a.rank < b.rank
		end)
		for _, c in h do
			if legal[c.rank] then
				R.Action:FireServer("play", { c.id })
				return
			end
		end
	else
		for _, c in me.ups do
			if c and legal[c.rank] then
				R.Action:FireServer("play", { c.id })
				return
			end
		end
	end
	R.Action:FireServer("pickup")
end
function A.myTurn()
	local v = A.view
	return v and v.phase == "play" and v.turn == v.you
end
function A.waitTurn(seconds)
	local t0 = os.clock()
	repeat
		task.wait(0.25)
	until A.myTurn() or (A.view and A.view.phase == "over") or os.clock() - t0 > (seconds or 40)
	task.wait(2.2)
	return A.view and (A.view.phase .. " turn " .. tostring(A.view.turn)) or "no view"
end
function A.start()
	if A.conn then
		return A
	end
	A.conn = R.State.OnClientEvent:Connect(function(view, events)
		A.view = view
		for _, e in events or {} do
			A.seen[e.type] = (A.seen[e.type] or 0) + 1
		end
		if not view or A.hold then
			return
		end
		local me = view.players[view.you]
		if view.phase == "setup" and not me.upsChosen and me.hand and #me.hand >= 6 then
			R.Action:FireServer("chooseUps", { me.hand[1].id, me.hand[2].id, me.hand[3].id })
		elseif view.phase == "play" and view.turn == view.you and not A.holdTurn then
			task.delay(0.4, function()
				if A.view == view then
					A.move(view)
				end
			end)
		end
	end)
	R.Rejected.OnClientEvent:Connect(function(...)
		table.insert(A.log, game:GetService("HttpService"):JSONEncode({ ... }))
	end)
	R.Action:FireServer("ready")
	return A
end
_G.auto = A
return A
