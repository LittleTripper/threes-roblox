--!strict
--[[
	Guide — pointing at the table instead of describing it.

	Two things, both drawn over the table and nothing else:

		markers  a gold TAP marker bobbing over each thing to tap (a card in your hand,
		         the pile, a face-down card)
		the tag  a small plate over the pile saying what its top card will accept
		         ("9 OR HIGHER"), so "the pile" and "the card on top" mean something

	ThreesClient decides what to point at; this only draws it. Like the name plates, they
	are drawn on the screen and moved every frame to stay over their spot on the table.
]]

local Players = game:GetService("Players")

local Scene = require(script.Parent.Scene)

local GOLD = Color3.fromRGB(244, 208, 116)
local INK = Color3.fromRGB(24, 12, 16)
local SANS = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local MARKER_SIZE = Vector2.new(0.085, 0.062) -- of the screen's height: across, and tall
local MARKER_WIDE = 0.17 -- across, when it says TAP AGAIN
local MARKER_HEIGHT = 0.7 -- studs above the thing it points at
local BOB = 0.012 -- of the screen's height the markers rise and fall
local BOB_RATE = 5.5
local TAG_HEIGHT = 0.45 -- studs above the top of the pile
local TAG_SIZE = Vector2.new(0.27, 0.05) -- of the screen's height

-- A thing to tap. `again` is for a card already pulled out: a second tap plays it.
export type Spot = { at: Vector3, again: boolean? }

type Marker = { frame: Frame, label: TextLabel, spot: Spot }

local Guide = {}

local gui: ScreenGui? = nil
local markers: { Marker } = {}
local shown = 0 -- how many of the markers are in use
local tag: Frame? = nil
local tagText: TextLabel? = nil
local tagShown = false

local function screen(): ScreenGui
	local existing = gui
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("ScreenGui")
	created.Name = "ThreesGuide"
	created.IgnoreGuiInset = true
	created.ResetOnSpawn = false
	created.DisplayOrder = 0 -- over the name plates, under every panel
	created.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = created
	return created
end

-- A gold "TAP" marker with a point on its underside. (Built from frames: the game's font
-- has no arrow in it.)
local function newMarker(): (Frame, TextLabel)
	local frame = Instance.new("Frame")
	frame.Name = "Marker"
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	local point = Instance.new("Frame")
	point.Name = "Point"
	point.AnchorPoint = Vector2.new(0.5, 0.5)
	point.Position = UDim2.fromScale(0.5, 0.66)
	point.Size = UDim2.fromScale(0.5, 0.5)
	point.Rotation = 45
	point.BackgroundColor3 = GOLD
	point.BorderSizePixel = 0
	point.Parent = frame
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = point
	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.Size = UDim2.fromScale(1, 0.66)
	pill.BackgroundColor3 = GOLD
	pill.BorderSizePixel = 0
	pill.Parent = frame
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = pill
	local edge = Instance.new("UIStroke")
	edge.Color = INK
	edge.Thickness = 2
	edge.Parent = pill
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.76, 0.66)
	label.Position = UDim2.fromScale(0.12, 0.17)
	label.BackgroundTransparency = 1
	label.FontFace = SANS
	label.Text = "TAP"
	label.TextScaled = true
	label.TextColor3 = INK
	label.Parent = pill
	frame.Parent = screen()
	return frame, label
end

-- Points a marker at each of these spots on the table, and at nothing else.
function Guide.point(spots: { Spot })
	for i, spot in ipairs(spots) do
		local existing: Marker? = markers[i]
		local marker: Marker
		if existing and existing.frame.Parent then
			marker = existing
			marker.spot = spot
		else
			local frame, label = newMarker()
			marker = { frame = frame, label = label, spot = spot }
			markers[i] = marker
		end
		marker.label.Text = if spot.again then "TAP AGAIN" else "TAP"
	end
	for i = #spots + 1, #markers do
		markers[i].frame.Visible = false
	end
	shown = #spots
end

local function newTag(): (Frame, TextLabel)
	local plate = Instance.new("Frame")
	plate.Name = "PileTag"
	plate.AnchorPoint = Vector2.new(0.5, 1)
	plate.BackgroundColor3 = INK
	plate.BackgroundTransparency = 0.12
	plate.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = plate
	local edge = Instance.new("UIStroke")
	edge.Color = GOLD
	edge.Thickness = 1.5
	edge.Parent = plate
	local words = Instance.new("TextLabel")
	words.Size = UDim2.fromScale(0.86, 0.58)
	words.Position = UDim2.fromScale(0.07, 0.21)
	words.BackgroundTransparency = 1
	words.FontFace = SANS
	words.TextScaled = true
	words.TextColor3 = GOLD
	words.Parent = plate
	plate.Parent = screen()
	return plate, words
end

-- The plate and its words, made the first time they are wanted.
local function tagParts(): (Frame, TextLabel)
	local plate, label = tag, tagText
	if plate and plate.Parent and label then
		return plate, label
	end
	local newPlate, newLabel = newTag()
	tag, tagText = newPlate, newLabel
	return newPlate, newLabel
end

-- Says what the pile will accept, on a plate over it; nil takes the plate away.
function Guide.tag(text: string?)
	tagShown = text ~= nil
	if text then
		local _, label = tagParts()
		label.Text = text
	elseif tag then
		tag.Visible = false
	end
end

function Guide.clear()
	Guide.point({})
	Guide.tag(nil)
end

-- Takes everything off the screen (you have left the table).
function Guide.forget()
	if gui then
		gui:Destroy()
	end
	gui = nil
	table.clear(markers)
	shown = 0
	tag, tagText, tagShown = nil, nil, false
end

-- Where a spot on the table is on the screen, or nil when it is behind the camera.
local function onScreen(camera: Camera, world: Vector3): Vector2?
	local point = camera:WorldToViewportPoint(world)
	return if point.Z > 0 then Vector2.new(point.X, point.Y) else nil
end

-- Keeps every marker and the tag over its spot as the camera moves.
function Guide.step(camera: Camera)
	if shown == 0 and not tagShown then
		return
	end
	local height = camera.ViewportSize.Y
	local rise = math.sin(os.clock() * BOB_RATE) * BOB * height
	for i = 1, shown do
		local marker = markers[i]
		local at = onScreen(camera, marker.spot.at + Vector3.new(0, MARKER_HEIGHT, 0))
		marker.frame.Visible = at ~= nil
		if at then
			local across = if marker.spot.again then MARKER_WIDE else MARKER_SIZE.X
			marker.frame.Size = UDim2.fromOffset(across * height, MARKER_SIZE.Y * height)
			marker.frame.Position = UDim2.fromOffset(at.X, at.Y + rise)
		end
	end
	if tagShown then
		local plate = tagParts()
		local at = onScreen(camera, Scene.pileTopPosition() + Vector3.new(0, TAG_HEIGHT, 0))
		plate.Visible = at ~= nil
		if at then
			plate.Size = UDim2.fromOffset(TAG_SIZE.X * height, TAG_SIZE.Y * height)
			plate.Position = UDim2.fromOffset(at.X, at.Y)
		end
	end
end

return Guide
