--!strict
--[[
	Seat — what sitting at the table does to you: your eyes, your seat's light,
	and your controls.

	The camera sits at seated eye level, never above the other players. On your
	move it leans in over your cards; otherwise it sits back. Whatever the shape
	of the window, it tips down far enough to keep your hand on screen.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Animal = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Animal"))
local Layout = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("TableLayout"))
local Scene = require(script.Parent.Scene)

local EYE = Vector3.new(0, 4.6, 11.6) -- where your eyes are, in your seat's frame
local EYE_TARGET = Vector3.new(0, 0.9, -2.0) -- and what they rest on
local LEAN_UP, LEAN_IN = 1.5, 1.6 -- studs your head moves when leaning in fully
local LEAN_RATE = 4
local WIDEST_VIEW = math.rad(53) -- half the horizontal field of view, at most
local TALLEST_VIEW = 66 -- degrees of vertical field of view, at most
local HAND_MARGIN_BACK = 0.06 -- how far inside the frame the hand's near edge sits, as a
local HAND_MARGIN_LEAN = 0.2 -- fraction of half the view: sitting back, and extra when leaning
local TIP_MAX = math.rad(50)
local GLANCE = math.rad(24) * 0.1 -- how far the view turns toward the pointer
local DRIFT_PITCH, DRIFT_YAW = 0.004, 0.005 -- a breath of idle movement
local DEFAULT_FIELD_OF_VIEW = 70

local LIGHT_HEIGHT = 8.5
local LIGHT_COLOR = Color3.fromRGB(255, 228, 184)
local LIGHT_FADE = TweenInfo.new(0.5)

-- How far you lean in: 0 sitting back, 1 right over your cards.
export type Attention = number

local Seat = {
	ON_YOUR_MOVE = 0.9 :: Attention,
	WAITING_TO_DEAL = 0.35 :: Attention,
	SITTING_BACK = 0.3 :: Attention,
}

local camera = workspace.CurrentCamera :: Camera
local baseCamera = CFrame.new()
local attentionGoal: Attention = 0
local attention: Attention = 0
local glanceGoal, glance = 0, 0 -- -1..1, where the pointer is across the screen
local shakeUntil, shakeAmount = 0, 0
local turnLights: { [number]: SpotLight } = {}

type Controls = { Enable: (self: Controls) -> (), Disable: (self: Controls) -> () }
local controls: Controls? = nil

local function setAvatarHidden(hidden: boolean)
	local character = Players.LocalPlayer.Character
	local body = character and Animal.bodyOf(character)
	if not body then
		return
	end
	local modifier = if hidden then 1 else 0
	for _, descendant in ipairs(body:GetDescendants()) do
		if descendant:IsA("BasePart") or descendant:IsA("Decal") then
			descendant.LocalTransparencyModifier = modifier
		end
	end
end

-- While seated, movement and jumping are off so nobody leaves by accident.
local function setSeatedControls(seated: boolean)
	local player = Players.LocalPlayer
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, not seated)
	end
	if seated and not controls then
		-- PlayerModule is Roblox's own; it is absent in some test setups
		local module = player:WaitForChild("PlayerScripts"):FindFirstChild("PlayerModule")
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(function()
				return (require :: any)(module):GetControls()
			end)
			if ok then
				controls = result
			end
		end
	end
	GuiService.TouchControlsEnabled = not seated -- no thumbstick over the cards on a phone
	if controls then
		if seated then
			controls:Disable()
		else
			controls:Enable()
		end
	end
end

local function buildLights()
	local folder = Instance.new("Folder")
	folder.Name = "ThreesLights"
	table.clear(turnLights)
	for p = 1, Scene.seatCount do
		local mine = p == Scene.you
		local holder = Instance.new("Part")
		holder.Size = Vector3.new(0.4, 0.4, 0.4)
		holder.Transparency = 1
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CFrame =
			CFrame.new((Scene.seatFrame(p) * CFrame.new(0, LIGHT_HEIGHT, if mine then 5.0 else 7.8)).Position)
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Angle = if mine then 52 else 44
		spot.Range = 24
		spot.Brightness = 0
		spot.Color = LIGHT_COLOR
		spot.Shadows = false
		spot.Parent = holder
		holder.Parent = folder
		turnLights[p] = spot
	end
	folder.Parent = workspace
	Scene.lightsFolder = folder
end

-- Call after Scene has been pointed at a table and seat.
function Seat.take()
	local frame = Scene.yourFrame()
	baseCamera = CFrame.lookAt((frame * CFrame.new(EYE)).Position, (frame * CFrame.new(EYE_TARGET)).Position)
	attention, attentionGoal = 0, 0
	glance, glanceGoal = 0, 0
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = baseCamera
	buildLights()
	setSeatedControls(true)
	Players.LocalPlayer:SetAttribute("AtTable", true) -- the shop stays shut while you play
end

function Seat.leave()
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
	camera.FieldOfView = DEFAULT_FIELD_OF_VIEW
	local lights = Scene.lightsFolder
	if lights then
		lights:Destroy()
		Scene.lightsFolder = nil
	end
	table.clear(turnLights)
	setAvatarHidden(false)
	setSeatedControls(false)
	Players.LocalPlayer:SetAttribute("AtTable", nil)
end

function Seat.eye(): Vector3
	return baseCamera.Position
end

function Seat.setAttention(value: Attention)
	attentionGoal = value
end

-- Tells the camera where the pointer is across the screen, -1 (left) to 1 (right).
function Seat.glance(x: number)
	glanceGoal = math.clamp(x, -1, 1)
end

function Seat.shake(amount: number, seconds: number)
	shakeAmount = amount
	shakeUntil = os.clock() + seconds
end

-- Lights seat p (nil: none). `brightness` 0 turns every light off.
function Seat.light(lit: number?, brightness: number, instantly: boolean?)
	for p, spot in turnLights do
		local goal = if p == lit then brightness else 0
		if instantly then
			spot.Brightness = goal
		else
			TweenService:Create(spot, LIGHT_FADE, { Brightness = goal }):Play()
		end
	end
end

function Seat.step(dt: number)
	camera.CameraType = Enum.CameraType.Scriptable
	local viewport = camera.ViewportSize
	local aspect = viewport.X / math.max(viewport.Y, 1)
	camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
	camera.FieldOfView = math.min(TALLEST_VIEW, math.deg(2 * math.atan(math.tan(WIDEST_VIEW) / aspect)))

	local follow = 1 - math.exp(-LEAN_RATE * dt)
	attention += (attentionGoal - attention) * follow
	glance += (glanceGoal - glance) * follow
	local lean = math.clamp(attention, 0, 1)
	local forward = (baseCamera.LookVector * Vector3.new(1, 0, 1)).Unit
	local eye = baseCamera.Position + Vector3.new(0, LEAN_UP * lean, 0) + forward * LEAN_IN * lean

	-- tip down until the near edge of your hand is inside the frame
	local nearEdge = (Scene.yourFrame() * CFrame.new(0, 0, Scene.HAND_ROW + Layout.CARD_SIZE.X / 2)).Position - eye
	local edgeDown = math.atan2(-nearEdge.Y, Vector3.new(nearEdge.X, 0, nearEdge.Z).Magnitude)
	local baseDown = -math.asin(baseCamera.LookVector.Y)
	local halfView = math.rad(camera.FieldOfView) / 2
	local margin = (HAND_MARGIN_BACK + HAND_MARGIN_LEAN * lean) * halfView
	local tip = math.clamp(edgeDown - halfView + margin - baseDown, 0, TIP_MAX)

	local now = os.clock()
	local cf = CFrame.new(eye)
		* CFrame.Angles(0, -glance * GLANCE, 0)
		* baseCamera.Rotation
		* CFrame.Angles(-tip, 0, 0)
		* CFrame.Angles(math.sin(now * 0.9) * DRIFT_PITCH, math.sin(now * 0.6) * DRIFT_YAW, 0)
	if now < shakeUntil then
		cf *= CFrame.new((math.random() - 0.5) * shakeAmount, (math.random() - 0.5) * shakeAmount, 0)
	end
	camera.CFrame = cf

	-- you sit where the camera is, so your own avatar would only block the view
	setAvatarHidden(true)
end

return Seat
