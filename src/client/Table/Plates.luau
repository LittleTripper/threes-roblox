--!strict
--[[
	Plates — a small name over each other seat, so you know who you are playing.
]]

local Players = game:GetService("Players")

local Scene = require(script.Parent.Scene)

local PLATE_HEIGHT = 4.25 -- studs above the felt, over an animal's head
local BACKING = Color3.fromRGB(24, 30, 40)
local EDGE_MARGIN = 0.09 -- plates stay this fraction of the screen away from its sides
local TOP_MARGIN = 0.07

type Plate = { back: Frame, name: TextLabel }

local Plates = {}

local gui: ScreenGui? = nil
local plates: { [number]: Plate } = {}

local function screen(): ScreenGui
	local existing = gui
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("ScreenGui")
	created.Name = "ThreesNameplates"
	created.IgnoreGuiInset = true
	created.ResetOnSpawn = false
	created.DisplayOrder = -1
	created.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = created
	return created
end

-- Builds one empty plate for every seat but yours.
function Plates.build()
	local root = screen()
	root:ClearAllChildren()
	root.Enabled = true
	table.clear(plates)
	for p = 1, Scene.seatCount do
		if p ~= Scene.you then
			local back = Instance.new("Frame")
			back.AnchorPoint = Vector2.new(0.5, 1)
			back.Size = UDim2.fromScale(0.1, 0.038)
			back.BackgroundColor3 = BACKING
			back.BackgroundTransparency = 0.25
			back.Visible = false
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.2, 0)
			corner.Parent = back
			local name = Instance.new("TextLabel")
			name.BackgroundTransparency = 1
			name.Font = Enum.Font.GothamBold
			name.TextScaled = true
			name.TextColor3 = Color3.new(1, 1, 1) -- see Plates.gild
			name.Size = UDim2.fromScale(0.9, 0.76)
			name.Position = UDim2.fromScale(0.05, 0.12)
			name.Text = ""
			name.Parent = back
			back.Parent = root
			plates[p] = { back = back, name = name }
		end
	end
end

local PLAIN = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(244, 208, 116)

-- Writes seat p's name in gold (a VIP) or in white.
function Plates.gild(p: number, gold: boolean)
	local plate = plates[p]
	if plate then
		plate.name.TextColor3 = if gold then GOLD else PLAIN
	end
end

-- Names seat p, or hides its plate when the name is empty.
function Plates.set(p: number, name: string)
	local plate = plates[p]
	if plate then
		plate.name.Text = name
		plate.back.Visible = name ~= ""
	end
end

function Plates.hide()
	if gui then
		gui.Enabled = false
	end
end

-- Keeps every plate over its seat as the camera moves.
function Plates.step(camera: Camera)
	local root = gui
	if not root then
		return
	end
	local size = root.AbsoluteSize
	for p, plate in plates do
		local world = (Scene.seatFrame(p) * CFrame.new(0, PLATE_HEIGHT, Scene.ANIMAL_RADIUS)).Position
		local point = camera:WorldToViewportPoint(world)
		local x = math.clamp(point.X, size.X * EDGE_MARGIN, size.X * (1 - EDGE_MARGIN))
		plate.back.Position = UDim2.fromOffset(x, math.max(point.Y, size.Y * TOP_MARGIN))
	end
end

return Plates
