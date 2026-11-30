--!strict
--[[
	Motion — moving a card from where it is to where it belongs.

	Dealt, drawn and collected cards travel on a simple arc. A thrown card also
	spins, tips in the air, and slides a touch past its spot before settling back,
	which is most of what makes a play feel like a throw.
]]

local RunService = game:GetService("RunService")

local Motion = {}

-- Moves `part` to `target` over `seconds`, rising `arc` studs at mid-flight.
-- `spin` (radians, signed) turns the move into a throw. `onDone` runs on arrival.
function Motion.fly(part: BasePart, target: CFrame, seconds: number, arc: number, onDone: (() -> ())?, spin: number?)
	local start = part.CFrame
	local startTime = os.clock()
	local turn = spin or 0
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		if not part.Parent then
			connection:Disconnect()
			return
		end
		local a = math.clamp((os.clock() - startTime) / seconds, 0, 1)
		local eased = 1 - (1 - a) ^ 3
		local air = 4 * a * (1 - a)
		local cf: CFrame
		if turn ~= 0 then
			-- overshoot the landing spot slightly, then come back to it
			local b = a - 1
			local travel = 1 + 2.4 * b ^ 3 + 1.4 * b ^ 2
			cf = (start:Lerp(target, travel) + Vector3.new(0, arc * air, 0))
				* CFrame.Angles(0, turn * (1 - eased), 0)
				* CFrame.Angles(air * 0.35, 0, 0)
		else
			cf = start:Lerp(target, eased) + Vector3.new(0, arc * air, 0)
		end
		part.CFrame = cf
		if a >= 1 then
			connection:Disconnect()
			if onDone then
				onDone()
			end
		end
	end)
end

-- Like fly, and the part is destroyed when it arrives (a stand-in card reaching a hand).
function Motion.flyAway(part: BasePart, target: CFrame, seconds: number, arc: number)
	Motion.fly(part, target, seconds, arc, function()
		part:Destroy()
	end)
end

-- A random left-or-right spin for a thrown card.
function Motion.throwSpin(): number
	return (if math.random() < 0.5 then -1 else 1) * (1.4 + math.random() * 1.8)
end

return Motion
