--!strict
--[[
	TourScreen — what is drawn over the world during the first-visit tour.

	Two black bars close in from the top and bottom, like a film. The words sit on
	the lower bar: a title, a sentence or two, a row of dots for how far along you
	are, and NEXT. SKIP is always in the top corner. The words dip out and back in
	each time the stop changes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local packages = ReplicatedStorage:WaitForChild("Packages")
local Ripple = require(packages:WaitForChild("Ripple"))
local Vide = require(packages:WaitForChild("Vide"))

local Button = require(script.Parent.Parent.Ui.Button)
local Theme = require(script.Parent.Parent.Ui.Theme)
local fit = require(script.Parent.Parent.Ui.fit)
local watch = require(script.Parent.Parent.Ui.watch)
local Stops = require(script.Parent.Stops)

local create = Vide.create
local source = Vide.source

local BAR_TOP, BAR_BOTTOM = 70, 176 -- pixels, in the 1000 x 620 layout
local DOT, DOT_GAP = 8, 8

export type Props = {
	active: () -> boolean,
	step: () -> number,
	onNext: () -> (),
	onSkip: () -> (),
}

local function TourScreen(props: Props): ScreenGui
	local scale = fit()
	local bars, barsSpring = Ripple.useSpring(0, Theme.spring.slide) -- 0 open, 1 closed in
	local words, wordsSpring = Ripple.useSpring(0, Theme.spring.fade)
	local kept = source(false) -- stays drawn until the bars have opened again
	-- the words on show: they change only while they are faded out
	local shownStep = source(1)

	watch(props.active, function(active: boolean)
		if active then
			kept(true)
		else
			wordsSpring:setGoal(0)
			task.delay(0.6, function()
				if not props.active() then
					kept(false)
				end
			end)
		end
		barsSpring:setGoal(if active then 1 else 0)
	end)
	watch(props.step, function(step: number)
		wordsSpring:setGoal(0)
		task.delay(0.22, function()
			if props.step() == step and props.active() then
				shownStep(step)
				wordsSpring:setGoal(1)
			end
		end)
	end)

	local function stop(): Stops.Stop
		return Stops[math.clamp(shownStep(), 1, #Stops)]
	end
	local function faded(): number
		return 1 - math.clamp(words(), 0, 1)
	end
	local function closed(): number
		return math.clamp(bars(), 0, 1)
	end

	local dots: { Instance } = {}
	for i = 1, #Stops do
		table.insert(
			dots,
			create("Frame")({
				Name = "Dot" .. i,
				LayoutOrder = i,
				Size = UDim2.fromOffset(DOT, DOT),
				BackgroundColor3 = function(): Color3
					return if i <= props.step() then Theme.gold else Theme.dim
				end,
				create("UICorner")({ CornerRadius = UDim.new(1, 0) }),
			})
		)
	end

	return create("ScreenGui")({
		Name = "ThreesTour",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 20,
		Enabled = kept,

		create("Frame")({
			Name = "Fit",
			Size = function(): UDim2
				return UDim2.fromScale(1 / scale(), 1 / scale())
			end,
			BackgroundTransparency = 1,
			create("UIScale")({ Scale = scale }),

			create("Frame")({
				Name = "TopBar",
				AnchorPoint = Vector2.new(0, 1),
				Position = function(): UDim2
					return UDim2.fromOffset(0, BAR_TOP * closed())
				end,
				Size = UDim2.new(1, 0, 0, BAR_TOP),
				BackgroundColor3 = Theme.black,
				BorderSizePixel = 0,
				Active = true, -- taps on the bars do nothing to the world behind
			}),

			create("Frame")({
				Name = "BottomBar",
				Position = function(): UDim2
					return UDim2.new(0, 0, 1, -BAR_BOTTOM * closed())
				end,
				Size = UDim2.new(1, 0, 0, BAR_BOTTOM),
				BackgroundColor3 = Theme.black,
				BorderSizePixel = 0,
				Active = true,

				create("Frame")({
					Name = "Edge",
					Size = UDim2.new(1, 0, 0, 2),
					BackgroundColor3 = Theme.gold,
					BackgroundTransparency = 0.5,
					BorderSizePixel = 0,
				}),
				create("TextLabel")({
					Name = "Title",
					Position = UDim2.fromOffset(60, 24),
					Size = UDim2.new(1, -330, 0, 34),
					BackgroundTransparency = 1,
					FontFace = Theme.serif,
					Text = function(): string
						return stop().title
					end,
					TextSize = 28,
					TextColor3 = Theme.gold,
					TextTransparency = faded,
					TextXAlignment = Enum.TextXAlignment.Left,
				}),
				create("TextLabel")({
					Name = "Body",
					Position = UDim2.fromOffset(60, 64),
					Size = UDim2.new(1, -330, 0, 72),
					BackgroundTransparency = 1,
					FontFace = Theme.sans,
					Text = function(): string
						return stop().body
					end,
					TextSize = 18,
					TextWrapped = true,
					LineHeight = 1.15,
					TextColor3 = Theme.cream,
					TextTransparency = faded,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
				}),
				create("Frame")({
					Name = "Dots",
					Position = UDim2.new(0, 60, 1, -26),
					Size = UDim2.fromOffset(#Stops * (DOT + DOT_GAP), DOT),
					BackgroundTransparency = 1,
					create("UIListLayout")({
						FillDirection = Enum.FillDirection.Horizontal,
						Padding = UDim.new(0, DOT_GAP),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					dots,
				}),
				Button({
					name = "Next",
					anchorPoint = Vector2.new(1, 0.5),
					position = UDim2.new(1, -60, 0.5, 0),
					size = UDim2.fromOffset(170, 56),
					text = function(): string
						return if props.step() >= #Stops then "PLAY" else "NEXT"
					end,
					textSize = 20,
					color = function(): Color3
						return Theme.gold
					end,
					textColor = function(): Color3
						return Theme.inkOnGold
					end,
					enabled = props.active,
					onTap = props.onNext,
				}),
			}),

			-- SKIP rides down with the top bar
			create("Frame")({
				Name = "SkipHolder",
				AnchorPoint = Vector2.new(1, 0),
				Position = function(): UDim2
					return UDim2.new(1, -24, 0, -60 + 72 * closed())
				end,
				Size = UDim2.fromOffset(104, 44),
				BackgroundTransparency = 1,

				Button({
					name = "Skip",
					size = UDim2.fromOffset(104, 40),
					text = "SKIP",
					textSize = 14,
					radius = 14,
					lip = 3,
					color = function(): Color3
						return Theme.wineDeep
					end,
					outline = function(): Color3?
						return Theme.gold
					end,
					enabled = props.active,
					onTap = props.onSkip,
				}),
			}),
		}),
	}) :: ScreenGui
end

return TourScreen
