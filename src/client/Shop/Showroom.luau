--!strict
--[[
	Showroom — the camera and the stage while the shop is open.

	The shop is a real room on the square (see ThreesLobbyBuilder, Shop). Opening
	the shop cuts the camera to it wherever you are standing. Characters are
	looked at on their plinths; auras and hats are tried on by a copy of your own
	avatar that turns slowly on the round stage.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared:WaitForChild("Catalog"))
local Looks = require(shared:WaitForChild("Looks"))
local Types = require(shared:WaitForChild("Types"))

type Item = Types.Item

local RENDER_STEP = "ThreesShowroom"
local GLIDE_RATE = 5 -- how quickly the camera settles on a new view
local TURN_SPEED = 0.5 -- radians per second the stage turns
local FIELD_OF_VIEW = 50
local NAME_FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

local Showroom = {}

-- Called when a character on its plinth is tapped, with its item id.
Showroom.onCharacterTapped = nil :: ((id: string) -> ())?

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera :: Camera

local shop: Model? = nil
local goal = CFrame.new()
local mannequin: Model? = nil
local turned = 0
local labels: { [Model]: BillboardGui } = {} -- a name over each character; only the chosen one shows
local open = false
local showingCharacters = false
local ring: Highlight? = nil -- the gold outline round the character you are looking at

local function findShop(): Model?
	local lobby = workspace:FindFirstChild("ThreesLobby")
	local found = lobby and lobby:FindFirstChild("Shop")
	return if found and found:IsA("Model") then found else nil
end

local function stage(): BasePart?
	local part = shop and shop:FindFirstChild("Stage")
	return if part and part:IsA("BasePart") then part else nil
end

-- The animal on show for a character item.
local function animalFor(item: Item): Model?
	local model = shop and shop:FindFirstChild("Character_" .. item.id)
	return if model and model:IsA("Model") then model else nil
end

-- The shop's front door is on its west side, so "toward the door" is -X.
local TOWARD_DOOR = Vector3.new(-1, 0, 0)

local function viewOf(subject: Vector3, back: number, up: number, aside: number): CFrame
	local eye = subject + TOWARD_DOOR * back + Vector3.new(0, up, aside)
	return CFrame.lookAt(eye, subject)
end

local function clearMannequin()
	if mannequin then
		mannequin:Destroy()
		mannequin = nil
	end
end

-- Stands a copy of your avatar on the stage. Returns it, or nil if there is nothing to copy.
local function standMannequin(): Model?
	clearMannequin()
	local character = player.Character
	local platform = stage()
	if not character or not platform then
		return nil
	end
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = false
	for _, descendant in ipairs(copy:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.LocalTransparencyModifier = 0
			if descendant.Name == "ThreesAura" then
				descendant.Transparency = 1 -- the aura's unseen box stays unseen
			end
		elseif descendant:IsA("LuaSourceContainer") or descendant:IsA("Sound") then
			descendant:Destroy()
		end
	end
	local humanoid = copy:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	copy.Name = "ShopMannequin"
	local height = copy:GetExtentsSize().Y
	copy:PivotTo(
		CFrame.new(platform.Position + Vector3.new(0, platform.Size.X / 2 + height / 2, 0))
			* CFrame.Angles(0, math.pi / 2, 0)
	)
	copy.Parent = workspace
	mannequin = copy
	turned = 0
	return copy
end

local function nameOver(model: Model, text: string)
	local label = Instance.new("BillboardGui")
	label.Name = "ShopName"
	label.Size = UDim2.fromScale(5.5, 1)
	label.StudsOffsetWorldSpace = Vector3.new(0, model:GetExtentsSize().Y / 2 + 0.8, 0)
	label.Adornee = model
	label.LightInfluence = 0
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.fromScale(1, 1)
	name.Text = text
	name.TextScaled = true
	name.FontFace = NAME_FONT
	name.TextColor3 = Color3.fromRGB(244, 232, 208)
	name.TextStrokeTransparency = 0.6
	name.Parent = label
	label.Parent = model
	label.Enabled = false
	labels[model] = label
end

-- Opens the room: takes the camera and names the characters. Returns false if the shop is not there.
function Showroom.open(): boolean
	shop = findShop()
	local platform = stage()
	if not shop or not platform then
		return false
	end
	open = true
	for _, item in ipairs(Catalog.ofKind(Catalog.CHARACTER)) do
		local animal = animalFor(item)
		if animal then
			nameOver(animal, item.name)
		end
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FIELD_OF_VIEW
	Showroom.showKind(Catalog.CHARACTER)
	camera.CFrame = goal
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 2, function(dt: number)
		camera.CFrame = camera.CFrame:Lerp(goal, 1 - math.exp(-GLIDE_RATE * dt))
		local model = mannequin
		if model then
			turned += dt * TURN_SPEED
			local pivot = model:GetPivot()
			model:PivotTo(CFrame.new(pivot.Position) * CFrame.Angles(0, math.pi / 2 + turned, 0))
		end
	end)
	return true
end

function Showroom.close()
	if not open then
		return
	end
	open = false
	RunService:UnbindFromRenderStep(RENDER_STEP)
	clearMannequin()
	if ring then
		ring:Destroy()
		ring = nil
	end
	for _, label in labels do
		label:Destroy()
	end
	table.clear(labels)
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = 70
	-- you may have become a different animal while the shop was open
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

-- Turns to the part of the room where a kind of item is shown.
function Showroom.showKind(kind: Types.ItemKind)
	local platform = stage()
	if not platform then
		return
	end
	for _, label in labels do
		label.Enabled = false
	end
	showingCharacters = kind == Catalog.CHARACTER
	if ring then
		ring.Adornee = nil
	end
	if kind == Catalog.CHARACTER then
		clearMannequin()
		-- all four plinths at once
		local sum, count = Vector3.zero, 0
		for _, item in ipairs(Catalog.ofKind(kind)) do
			local animal = animalFor(item)
			if animal then
				sum += animal:GetPivot().Position
				count += 1
			end
		end
		if count > 0 then
			goal = viewOf(sum / count + Vector3.new(0, 1.2, 0), 23, 3.6, 0)
		end
	else
		if not mannequin then
			standMannequin()
		end
		goal = viewOf(platform.Position + Vector3.new(0, 2.6, 0), 13.5, 1.8, 2.5)
	end
end

-- Looks closely at one item: a character on its plinth, or an aura or hat on your copy.
function Showroom.showItem(item: Item, wearing: { [string]: string })
	if item.kind == Catalog.CHARACTER then
		local animal = animalFor(item)
		if animal then
			-- the back row stands on tall plinths: look down on it over the heads in front
			local at = animal:GetPivot().Position
			local platform = stage()
			local raised = platform ~= nil and at.Y - platform.Position.Y > 3
			goal = viewOf(at + Vector3.new(0, 1.8, 0), 13, if raised then 5.4 else 1.8, 1.4)
			for model, label in labels do
				label.Enabled = model == animal
			end
			local outline = ring or Instance.new("Highlight")
			outline.FillTransparency = 1
			outline.OutlineColor = Color3.fromRGB(226, 184, 84)
			outline.OutlineTransparency = 0.1
			outline.DepthMode = Enum.HighlightDepthMode.Occluded
			outline.Adornee = animal
			outline.Parent = animal
			ring = outline
		end
		return
	end
	local model = mannequin or standMannequin()
	local platform = stage()
	if item.kind == Catalog.WIN and platform then
		Looks.celebrate(workspace, platform.Position + Vector3.new(0, 2, 0), item.id)
	end
	if model then
		-- what you already wear, with this item swapped in
		local look = table.clone(wearing)
		look[item.kind] = item.id
		Looks.dress(model, look)
	end
end

-- Tapping a character on its plinth picks it, the same as tapping its card.
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or not open or not showingCharacters then
		return
	end
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
		return
	end
	-- the animals cannot be hit by a ray (they are scenery), so judge the tap on the screen:
	-- the nearest character whose middle is within its own width of the finger
	local tap = Vector2.new(input.Position.X, input.Position.Y)
	local nearest: string? = nil
	local nearestDistance = math.huge
	for _, item in ipairs(Catalog.ofKind(Catalog.CHARACTER)) do
		local animal = animalFor(item)
		if animal then
			local middle = animal:GetPivot().Position + Vector3.new(0, 2.6, 0)
			local point, visible = camera:WorldToScreenPoint(middle)
			local edge = camera:WorldToScreenPoint(middle + camera.CFrame.RightVector * 2)
			local reach = math.abs(edge.X - point.X) * 1.3
			local distance = (Vector2.new(point.X, point.Y) - tap).Magnitude
			if visible and distance < reach and distance < nearestDistance then
				nearest, nearestDistance = item.id, distance
			end
		end
	end
	if nearest and Showroom.onCharacterTapped then
		Showroom.onCharacterTapped(nearest)
	end
end)

-- Dresses your copy in exactly what you wear (after buying, wearing or taking off).
function Showroom.showWearing(wearing: { [string]: string })
	if mannequin then
		Looks.dress(mannequin, wearing)
	end
end

return Showroom
