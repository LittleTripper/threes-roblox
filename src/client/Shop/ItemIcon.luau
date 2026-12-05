--!strict
--[[
	ItemIcon — the small picture on a shop card.

	What it draws depends on what the item is:
		character   the animal itself, head and shoulders, in a little 3D window
		hat         the hat itself, the same way
		aura        a ring and a glow in the aura's colour (its own motif for two of them)
		win         a burst in the moment's colour
		chips       a chip

	A card keeps its place in the row while what it sells changes with the tab, so
	the picture is rebuilt whenever its item changes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Vide"))
local Animal = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Animal"))
local Catalog = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Catalog"))
local Looks = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Looks"))

local ModelWindow = require(script.Parent.Parent.Ui.ModelWindow)
local Theme = require(script.Parent.Parent.Ui.Theme)
local watch = require(script.Parent.Parent.Ui.watch)

local create = Vide.create

export type Picture = {
	kind: string, -- an item kind from Catalog, or "chips"
	id: string,
	color: Color3,
}

export type Props = {
	picture: () -> Picture,
	transparency: () -> number,
	position: UDim2,
	size: UDim2,
}

local SUIT_CELL = Vector2.new(256, 256) -- one picture of the suits sheet

-- Each returns what it built and how to fade it (0 solid .. 1 unseen).
type Built = { instance: Instance, fade: (number) -> () }

local function image(texture: string, color: Color3, scale: number): ImageLabel
	local label = Instance.new("ImageLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(scale, scale)
	label.SizeConstraint = Enum.SizeConstraint.RelativeYY
	label.BackgroundTransparency = 1
	label.Image = texture
	label.ImageColor3 = color
	label.ZIndex = 2
	return label
end

local function images(labels: { ImageLabel }): Built
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 2
	for _, label in labels do
		label.Parent = holder
	end
	return {
		instance = holder,
		fade = function(transparency: number)
			for _, label in labels do
				label.ImageTransparency = transparency
			end
		end,
	}
end

-- A little window onto one model, looked at from `from` toward `at`.
local function window(model: Model, from: Vector3, at: Vector3): Built
	local viewport = ModelWindow(model, from, at)
	return {
		instance = viewport,
		fade = function(transparency: number)
			viewport.ImageTransparency = transparency
		end,
	}
end

local function character(id: string): Built?
	local folder = ReplicatedStorage:FindFirstChild(Looks.PORTRAITS)
	local animal = folder and folder:FindFirstChild(id)
	if not animal or not animal:IsA("Model") then
		return nil
	end
	-- head and shoulders, from in front and a little above
	return window(animal:Clone(), Vector3.new(0.7, 4.5, -8), Vector3.new(0, 3.9, 0))
end

-- A layer, shown on the animal everybody starts as.
local function layer(kind: string, id: string): Built
	local animal = Animal.seat(Animal.lookFor({ [kind] = id }))
	animal:PivotTo(CFrame.new())
	return window(animal, Vector3.new(0.7, 4.5, -8), Vector3.new(0, 3.9, 0))
end

local function hat(id: string): Built?
	local model = Looks.buildHat(id, CFrame.new())
	return if model then window(model, Vector3.new(1.1, 1.9, -3.9), Vector3.new(0, 0.55, 0)) else nil
end

local function aura(id: string, color: Color3): Built
	if id == "fullhouse" then
		local suit = image(Looks.SUITS, color, 0.8)
		suit.ImageRectSize = SUIT_CELL
		return images({ image(Looks.RING, Theme.gold, 1.05), suit })
	elseif id == "highroller" then
		return images({ image(Looks.RING, color, 1.05), image(Looks.CHIP, color, 0.62) })
	end
	return images({ image(Looks.RING, color, 1.05), image(Looks.MOTE, color, 0.95) })
end

local function build(picture: Picture): Built
	local kind, id, color = picture.kind, picture.id, picture.color
	local built: Built? = nil
	if kind == "character" then
		built = character(id)
	elseif table.find(Catalog.LAYERS, kind) then
		built = layer(kind, id)
	elseif kind == "hat" then
		built = hat(id)
	elseif kind == "aura" then
		built = aura(id, color)
	elseif kind == "chips" then
		built = images({ image(Looks.CHIP, color, 0.9) })
	end
	-- a win moment, or anything whose own picture could not be made: a burst of its colour
	return built or images({ image(Looks.MOTE, color, 1.25), image(Looks.MOTE, Theme.cream, 0.5) })
end

local function ItemIcon(props: Props): Frame
	local holder = create("Frame")({
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = props.position,
		Size = props.size,
		BackgroundTransparency = 1,
		ZIndex = 2,
	}) :: Frame

	local current: Built? = nil
	local function key(): string
		local picture = props.picture()
		return picture.kind .. ":" .. picture.id
	end
	watch(key, function()
		if current then
			current.instance:Destroy()
		end
		local built = build(props.picture())
		built.fade(props.transparency())
		built.instance.Parent = holder
		current = built
	end)
	Vide.effect(function()
		local transparency = props.transparency()
		if current then
			current.fade(transparency)
		end
	end)
	return holder
end

return ItemIcon
