--!strict
--[[
	Townsfolk — the animals standing about the square: alive, and ready to talk.

	The server stands them there (see the server's Townsfolk). Here each one breathes,
	blinks and turns its head to watch you when you come near. Press Talk and the camera
	steps in close while they say their next few lines in a panel at the bottom of the
	screen, a letter at a time in their own voice. Tap for the next line; after the last
	the camera goes back to you.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Animal = require(shared:WaitForChild("Animal"))
local Townsfolk = require(shared:WaitForChild("Townsfolk"))

local AnimalRig = require(script.Parent:WaitForChild("AnimalRig"))
local Sfx = require(script.Parent:WaitForChild("Ui"):WaitForChild("Sfx"))
local Theme = require(script.Parent:WaitForChild("Ui"):WaitForChild("Theme"))

local NOTICE = 26 -- studs: nearer than this, they watch you
local HEAD_TURN = 1.1 -- radians a head will turn to follow you
local BLINK_EVERY = NumberRange.new(2.5, 6)
local BLINK_SECONDS = 0.12
local LETTERS_PER_SECOND = 34
local VOICE_EVERY = 2 -- a blip every this many letters
local CAMERA_SETTLE = 7 -- how quickly the camera steps in to listen, per second
local CAMERA_STEP = "ThreesTalkCamera"
local CAMERA_BACK, CAMERA_ASIDE = 7, 2 -- where the camera stands to listen, from their face
local CAMERA_AIM_BELOW = 1.2 -- studs under their head it looks at, so they stand clear of the panel
local PANEL_SIZE = UDim2.fromScale(0.5, 0.2)
local VOICE_PITCH: { [string]: number } = { mittens = 1.25, bruno = 0.7, rusty = 0.95, clover = 1.4 }

type Actor = {
	rig: AnimalRig.Rig,
	seed: number,
	yaw: number,
	nextBlink: number,
	blinkUntil: number,
	talking: number, -- 0 to 1, eased: how much they are gesturing
	chat: number, -- which of their chats comes next
}

local player = Players.LocalPlayer
local random = Random.new()
local actors: { [Model]: Actor } = {}
local speaker: Model? = nil -- who is talking to you now

-- ---------------------------------------------------------------- bringing them to life

local function adopt(model: Instance)
	if not model:IsA("Model") or actors[model] then
		return
	end
	model:WaitForChild("Head", 5)
	local rig = AnimalRig.read(model)
	if rig then
		actors[model] = {
			rig = rig,
			seed = random:NextNumber(0, 10),
			yaw = 0,
			nextBlink = os.clock() + random:NextNumber(BLINK_EVERY.Min, BLINK_EVERY.Max),
			blinkUntil = 0,
			talking = 0,
			chat = 1,
		}
	end
end

task.spawn(function()
	local folder = workspace:WaitForChild(Townsfolk.FOLDER)
	folder.ChildAdded:Connect(adopt)
	for _, model in ipairs(folder:GetChildren()) do
		task.spawn(adopt, model)
	end
end)

RunService.Heartbeat:Connect(function(dt: number)
	local character = player.Character
	local you = character and character.PrimaryPart
	local now = os.clock()
	local follow = 1 - math.exp(-6 * dt)
	for model, actor in actors do
		local rig = actor.rig
		local wanted = 0
		if you then
			local to = rig.rest:PointToObjectSpace(you.Position)
			if to.Magnitude < NOTICE then
				wanted = math.clamp(math.atan2(-to.X, -to.Z), -HEAD_TURN, HEAD_TURN)
			end
		end
		actor.yaw += (wanted - actor.yaw) * follow
		actor.talking += ((if speaker == model then 1 else 0) - actor.talking) * follow
		local breath = math.sin(now * 2 + actor.seed)
		local chatter = math.sin(now * 9 + actor.seed) * actor.talking
		AnimalRig.apply(rig, {
			yaw = actor.yaw,
			nod = breath * 0.03 + chatter * 0.04,
			tilt = math.sin(now * 0.7 + actor.seed) * 0.05,
			armR = math.max(0, chatter) * 0.5 + actor.talking * 0.35,
			armL = math.max(0, -chatter) * 0.3,
		})
		if now >= actor.nextBlink then
			actor.blinkUntil = now + BLINK_SECONDS
			actor.nextBlink = now + random:NextNumber(BLINK_EVERY.Min, BLINK_EVERY.Max)
		end
		AnimalRig.blink(rig, now < actor.blinkUntil)
	end
end)

-- ---------------------------------------------------------------- the panel they talk in

local screen = Instance.new("ScreenGui")
screen.Name = "ThreesTalk"
screen.ResetOnSpawn = false
screen.IgnoreGuiInset = true
screen.DisplayOrder = 20
screen.Enabled = false
screen.Parent = player:WaitForChild("PlayerGui")

local panel = Instance.new("TextButton") -- the whole panel is the "next" button
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.fromScale(0.5, 0.95)
panel.Size = PANEL_SIZE
panel.BackgroundColor3 = Theme.night
panel.BackgroundTransparency = 0.05
panel.AutoButtonColor = false
panel.Text = ""
panel.Parent = screen
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0.12, 0)
corner.Parent = panel
local edge = Instance.new("UIStroke")
edge.Color = Theme.gold
edge.Thickness = 2
edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
edge.Parent = panel
local narrow = Instance.new("UISizeConstraint")
narrow.MinSize = Vector2.new(320, 96)
narrow.MaxSize = Vector2.new(640, 170)
narrow.Parent = panel

local function label(name: string, font: Font, color: Color3, position: UDim2, size: UDim2): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.BackgroundTransparency = 1
	text.FontFace = font
	text.TextColor3 = color
	text.TextScaled = true
	text.TextWrapped = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Position = position
	text.Size = size
	text.Parent = panel
	return text
end

local nameLabel = label("Name", Theme.serif, Theme.gold, UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.6, 0.2))
local words = label("Words", Theme.sansLight, Theme.cream, UDim2.fromScale(0.05, 0.36), UDim2.fromScale(0.9, 0.5))
local hint = label("Hint", Theme.sans, Theme.muted, UDim2.fromScale(0.8, 0.84), UDim2.fromScale(0.16, 0.11))
hint.TextXAlignment = Enum.TextXAlignment.Right
local wordsLimit = Instance.new("UITextSizeConstraint")
wordsLimit.MaxTextSize = 24
wordsLimit.Parent = words

-- ---------------------------------------------------------------- a conversation

local camera = workspace.CurrentCamera
local advance: BindableEvent = Instance.new("BindableEvent")

panel.Activated:Connect(function()
	advance:Fire()
end)

-- Types one line out. Returns once it is all shown and the player has tapped.
local function say(line: string, pitch: number)
	words.Text = line
	words.MaxVisibleGraphemes = 0
	hint.Text = ""
	local skipped = false
	local skip = advance.Event:Once(function()
		skipped = true
	end)
	local shown, total = 0, utf8.len(line) or #line
	while shown < total and not skipped do
		local dt = task.wait()
		local before = math.floor(shown)
		shown = math.min(total, shown + dt * LETTERS_PER_SECOND)
		words.MaxVisibleGraphemes = math.floor(shown)
		if math.floor(shown) ~= before and math.floor(shown) % VOICE_EVERY == 0 then
			Sfx.play("voice", { speed = pitch * random:NextNumber(0.94, 1.06) })
		end
	end
	skip:Disconnect()
	words.MaxVisibleGraphemes = -1
	hint.Text = "TAP"
	advance.Event:Wait()
end

local function listenFrom(model: Model): CFrame
	local head = model:FindFirstChild("Head") :: BasePart
	local stance = model:GetPivot()
	local eye = head.Position
		+ stance.LookVector * CAMERA_BACK
		+ stance.RightVector * CAMERA_ASIDE
		+ Vector3.new(0, 0.6, 0)
	local aim = head.Position + stance.RightVector * (CAMERA_ASIDE * 0.35) - Vector3.new(0, CAMERA_AIM_BELOW, 0)
	return CFrame.lookAt(eye, aim)
end

-- Your own animal steps out of the picture while somebody talks to you: you are stood
-- right in front of them, which is where the camera wants to be.
local function showYou(shown: boolean)
	local body = player.Character and Animal.bodyOf(player.Character)
	if not body then
		return
	end
	for _, item in ipairs(body:GetDescendants()) do
		if item:IsA("BasePart") or item:IsA("Decal") then
			item.LocalTransparencyModifier = if shown then 0 else 1
		elseif item:IsA("BillboardGui") or item:IsA("ParticleEmitter") or item:IsA("Light") then
			item.Enabled = shown -- (your aura would sparkle in front of the camera)
		end
	end
end

local function busy(): boolean
	return player:GetAttribute("AtTable") == true
		or player:GetAttribute("TourActive") == true
		or player:GetAttribute("PracticeActive") == true
		or camera.CameraType ~= Enum.CameraType.Custom
end

local function talkTo(model: Model, prompt: ProximityPrompt)
	local actor = actors[model]
	local id = model:GetAttribute(Townsfolk.ID)
	local who = if typeof(id) == "string" then Townsfolk.find(id) else nil
	if not actor or not who or speaker or busy() then
		return
	end
	speaker = model
	prompt.Enabled = false
	-- Held every frame, after the usual camera has had its say, so nothing else that
	-- touches the camera while they talk can take it away.
	local goal = listenFrom(model)
	showYou(false)
	RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = camera.CFrame:Lerp(goal, 1 - math.exp(-CAMERA_SETTLE * dt))
	end)

	nameLabel.Text = who.name
	words.Text = ""
	screen.Enabled = true
	local lines = who.chats[actor.chat]
	actor.chat = actor.chat % #who.chats + 1
	local pitch = VOICE_PITCH[who.id] or 1
	for _, line in ipairs(lines) do
		say(line, pitch)
	end

	screen.Enabled = false
	speaker = nil
	RunService:UnbindFromRenderStep(CAMERA_STEP)
	showYou(true)
	camera.CameraType = Enum.CameraType.Custom -- the usual camera glides back to you by itself
	prompt.Enabled = true
end

ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, who: Player)
	local model = prompt:FindFirstAncestorWhichIsA("Model")
	if who == player and model and model:GetAttribute(Townsfolk.ID) ~= nil then
		talkTo(model, prompt)
	end
end)
