--!strict
--[[
	ItemCard — one thing for sale in the shop's row: a colour disc, its name, and a
	line that is its price, OWNED or WEARING.

	Cards arrive one after another when the tab changes, the chosen one stays pressed
	with a gold line round it, and a card bumps when you choose it or buy it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local packages = ReplicatedStorage:WaitForChild("Packages")
local Ripple = require(packages:WaitForChild("Ripple"))
local Vide = require(packages:WaitForChild("Vide"))

local Button = require(script.Parent.Parent.Ui.Button)
local Theme = require(script.Parent.Parent.Ui.Theme)
local watch = require(script.Parent.Parent.Ui.watch)

local create = Vide.create
local source = Vide.source

export type Card = {
	id: string,
	title: string,
	tag: string, -- the line under the title: a price, OWNED, WEARING
	tagColor: Color3,
	swatch: Color3,
}

export type Props = {
	index: number,
	card: () -> Card,
	selected: () -> string?,
	deal: () -> number, -- changes when the row is dealt out again (a new tab, the shop opening)
	bought: () -> string?, -- the id of the item just bought, with a serial after "#"
	onPick: (id: string) -> (),
}

local function ItemCard(props: Props): Frame
	local hidden, hiddenSpring = Ripple.useSpring(1, Theme.spring.slide)
	local pop = source(0)

	local function isSelected(): boolean
		return props.selected() == props.card().id
	end

	watch(props.deal, function(deal: number)
		hiddenSpring:setPosition(1)
		hiddenSpring:setVelocity(0)
		hiddenSpring:setGoal(1)
		task.delay(0.08 + (props.index - 1) * Theme.STAGGER, function()
			if props.deal() == deal then
				hiddenSpring:setGoal(0)
			end
		end)
	end)
	watch(isSelected, function(now: boolean)
		if now then
			pop(pop() + 1)
		end
	end)
	watch(props.bought, function(bought: string?)
		if bought and string.match(bought, "^(.-)#") == props.card().id then
			pop(pop() + 1)
		end
	end)

	local function name(): string
		return "Card_" .. props.card().id
	end

	return Button({
		name = name, -- carries the item's id, so a test (or another screen) can find its card
		layoutOrder = props.index,
		size = UDim2.fromOffset(116, 118),
		radius = 12,
		color = function(): Color3
			return Theme.wineDeep
		end,
		outline = function(): Color3?
			return if isSelected() then Theme.gold else nil
		end,
		held = isSelected,
		hidden = hidden,
		pop = pop,
		onTap = function()
			props.onPick(props.card().id)
		end,
		content = function(transparency: () -> number): { Instance }
			return {
				create("Frame")({
					Name = "Swatch",
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 12),
					Size = UDim2.fromOffset(40, 40),
					ZIndex = 2,
					BackgroundColor3 = function(): Color3
						return props.card().swatch
					end,
					BackgroundTransparency = transparency,
					create("UICorner")({ CornerRadius = UDim.new(0.5, 0) }),
					create("UIStroke")({ Color = Theme.cream, Thickness = 2, Transparency = transparency }),
				}),
				create("TextLabel")({
					Name = "Title",
					Position = UDim2.new(0, 6, 0, 58),
					Size = UDim2.new(1, -12, 0, 22),
					ZIndex = 2,
					BackgroundTransparency = 1,
					FontFace = Theme.serif,
					TextScaled = true,
					TextColor3 = Theme.cream,
					TextTransparency = transparency,
					Text = function(): string
						return props.card().title
					end,
					create("UITextSizeConstraint")({ MaxTextSize = 17, MinTextSize = 9 }),
				}),
				create("TextLabel")({
					Name = "Tag",
					Position = UDim2.new(0, 6, 0, 84),
					Size = UDim2.new(1, -12, 0, 14),
					ZIndex = 2,
					BackgroundTransparency = 1,
					FontFace = Theme.sans,
					TextScaled = true,
					TextTransparency = transparency,
					Text = function(): string
						return props.card().tag
					end,
					TextColor3 = function(): Color3
						return props.card().tagColor
					end,
					create("UITextSizeConstraint")({ MaxTextSize = 12, MinTextSize = 8 }),
				}),
			}
		end,
	})
end

return ItemCard
