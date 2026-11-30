--!strict
--[[
	fit — one number that scales a screen laid out for 1000 x 620 to the window it
	is really in, so a layout is written once and fits a phone and a monitor.

		local scale = fit()
		create("UIScale")({ Scale = scale })

	Call it while building a Vide component: it stops listening when that component
	is destroyed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Vide"))

local DESIGN = Vector2.new(1000, 620)
local SMALLEST, LARGEST = 0.75, 1.2

local function fit(): () -> number
	local scale = Vide.source(1)
	local connection: RBXScriptConnection? = nil

	local function measure()
		local camera = workspace.CurrentCamera
		if camera then
			local size = camera.ViewportSize
			scale(math.clamp(math.min(size.X / DESIGN.X, size.Y / DESIGN.Y), SMALLEST, LARGEST))
		end
	end

	local function listen()
		if connection then
			connection:Disconnect()
		end
		local camera = workspace.CurrentCamera
		if camera then
			connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(measure)
		end
		measure()
	end

	local cameraChanged = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(listen)
	listen()
	Vide.cleanup(function()
		cameraChanged:Disconnect()
		if connection then
			connection:Disconnect()
		end
	end)
	return scale
end

return fit
