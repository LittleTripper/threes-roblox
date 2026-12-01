--!strict
--[[
	Tour — a short film of the place for someone's first visit.

		Tour.run()     -- yields until it is finished or skipped

	The camera glides from stop to stop (see Stops) while the words explain the game.
	NEXT moves on; SKIP ends it at once. The player cannot walk while it plays and
	gets their own camera back afterwards. While it runs the Player has the attribute
	`TourActive`, which the rest of the screen uses to stay out of the way.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Vide = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Vide"))

local Sfx = require(script.Parent.Ui.Sfx)
local Example = require(script.Example)
local Stops = require(script.Stops)
local TourScreen = require(script.TourScreen)

local RENDER_STEP = "ThreesTour"
local GLIDE_RATE = 2.2 -- how quickly the camera settles on a new stop
local FIELD_OF_VIEW = 55
local CUT_BEYOND = 200 -- studs: a move longer than this is a cut, not a glide
local OUT_SECONDS = 0.5 -- the bars opening again before the camera is handed back

local Tour = {}

local player = Players.LocalPlayer
local active = Vide.source(false)
local step = Vide.source(1)
local mounted = false
local finished: BindableEvent? = nil

local example: Example.Built? = nil -- the table the game is explained at, while the tour runs

-- Where a stop's two points are in the world.
local function points(stop: Stops.Stop): (Vector3, Vector3)
	local built = example
	if stop.atExample and built then
		return built.frame:PointToWorldSpace(stop.from), built.frame:PointToWorldSpace(stop.at)
	end
	return stop.from, stop.at
end

local function view(stop: Stops.Stop): CFrame
	local from, at = points(stop)
	return CFrame.lookAt(from, at)
end

-- The player's own movement controls, if the standard ones are in use.
local function controls(): any
	local ok, found = pcall(function()
		local scripts = player:WaitForChild("PlayerScripts", 2)
		local module = scripts and scripts:FindFirstChild("PlayerModule")
		return if module then (require(module) :: any):GetControls() else nil
	end)
	return if ok then found else nil
end

-- Asks for the map round a stop to be sent, so the camera does not arrive at nothing.
local function prepare(stop: Stops.Stop)
	task.spawn(function()
		pcall(function()
			local _, at = points(stop)
			player:RequestStreamAroundAsync(at, 3)
		end)
	end)
end

local function finish()
	local event = finished
	if event and active() then
		active(false)
		event:Fire()
	end
end

local function advance()
	if step() >= #Stops then
		finish()
	else
		step(step() + 1)
		prepare(Stops[step()])
		Sfx.play("whoosh", { volume = 0.12 })
	end
end

function Tour.isRunning(): boolean
	return active()
end

function Tour.run()
	if active() then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if not mounted then
		mounted = true
		Vide.mount(function()
			return TourScreen({ active = active, step = step, onNext = advance, onSkip = finish })
		end, player:WaitForChild("PlayerGui"))
	end
	local event = Instance.new("BindableEvent")
	finished = event
	local moving = controls()
	if moving then
		moving:Disable()
	end
	local ownType, ownView = camera.CameraType, camera.FieldOfView
	example = Example.build()
	for _, stop in Stops do
		prepare(stop)
	end

	step(1)
	active(true)
	player:SetAttribute("TourActive", true)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FIELD_OF_VIEW
	camera.CFrame = view(Stops[1])
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 3, function(dt: number)
		local goal = view(Stops[math.clamp(step(), 1, #Stops)])
		-- the example table stands far from the map: cut to and from it rather than fly there
		local far = (goal.Position - camera.CFrame.Position).Magnitude > CUT_BEYOND
		camera.CFrame = if far then goal else camera.CFrame:Lerp(goal, 1 - math.exp(-GLIDE_RATE * dt))
	end)

	event.Event:Wait()
	event:Destroy()
	finished = nil
	task.wait(OUT_SECONDS)
	RunService:UnbindFromRenderStep(RENDER_STEP)
	if example then
		example.destroy()
		example = nil
	end
	camera.CameraType = ownType
	camera.FieldOfView = ownView
	if moving then
		moving:Enable()
	end
	player:SetAttribute("TourActive", nil)
end

return Tour
