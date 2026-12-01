--!strict
--[[
	CoachCard — the coach's words during a practice game.

	A panel in the top-left corner: how far through the lesson you are, a title, and
	a sentence or two. When the coach is only talking it carries a button to go on.
	The words dip out and back in each time they change, and the panel gives a small
	bump so a new instruction is not missed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local packages = ReplicatedStorage:WaitForChild("Packages")
local Ripple = require(packages:WaitForChild("Ripple"))
local Vide = require(packages:WaitForChild("Vide"))

local Button = require(script.Parent.Parent.Ui.Button)
local Theme = require(script.Parent.Parent.Ui.Theme)
local fit = require(script.Parent.Parent.Ui.fit)
local watch = require(script.Parent.Parent.Ui.watch)

local create = Vide.create
local source = Vide.source

local WIDTH, HEIGHT = 400, 176

export type Words = { title: string, say: string, button: string?, step: number, of: number }

export type Props = {
	shown: () -> boolean,
	words: () -> Words,
	onButton: () -> (),
}

local function CoachCard(props: Props): ScreenGui
	local scale = fit()
	local hidden, hiddenSpring = Ripple.useSpring(1, Theme.spring.slide)
	local fade, fadeSpring = Ripple.useSpring(1, Theme.spring.fade)
	local bump, bumpSpring = Ripple.useSpring(0, Theme.spring.pop)
	local showing = source(props.words())

	watch(props.shown, function(shown: boolean)
		hiddenSpring:setGoal(if shown then 0 else 1)
	end)
	watch(props.words, function(words: Words)
		fadeSpring:setGoal(1)
		task.delay(0.16, function()
			if props.words() == words then
				showing(words)
				fadeSpring:setGoal(0)
				bumpSpring:impulse(-60)
			end
		end)
	end)

	local function faded(): number
		return math.clamp(fade(), 0, 1)
	end

	return create("ScreenGui")({
		Name = "ThreesCoach",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 6,

		create("Frame")({
			Name = "Fit",
			Size = function(): UDim2
				return UDim2.fromScale(1 / scale(), 1 / scale())
			end,
			BackgroundTransparency = 1,
			create("UIScale")({ Scale = scale }),

			create("Frame")({
				Name = "Card",
				Position = function(): UDim2
					return UDim2.fromOffset(18 - (WIDTH + 40) * hidden(), 18 + bump())
				end,
				Size = UDim2.fromOffset(WIDTH, HEIGHT),
				BackgroundColor3 = Theme.night,
				BackgroundTransparency = 0.06,
				Visible = function(): boolean
					return hidden() < 0.98
				end,
				create("UICorner")({ CornerRadius = UDim.new(0, 16) }),
				create("UIStroke")({ Color = Theme.gold, Thickness = 2 }),

				create("TextLabel")({
					Name = "Progress",
					Position = UDim2.fromOffset(20, 12),
					Size = UDim2.fromOffset(200, 16),
					BackgroundTransparency = 1,
					FontFace = Theme.sans,
					Text = function(): string
						local words = showing()
						return ("PRACTICE  ·  %d OF %d"):format(words.step, words.of)
					end,
					TextSize = 12,
					TextColor3 = Theme.muted,
					TextXAlignment = Enum.TextXAlignment.Left,
				}),
				create("TextLabel")({
					Name = "Title",
					Position = UDim2.fromOffset(20, 32),
					Size = UDim2.new(1, -40, 0, 28),
					BackgroundTransparency = 1,
					FontFace = Theme.serif,
					Text = function(): string
						return showing().title
					end,
					TextSize = 23,
					TextColor3 = Theme.gold,
					TextTransparency = faded,
					TextXAlignment = Enum.TextXAlignment.Left,
				}),
				create("TextLabel")({
					Name = "Say",
					Position = UDim2.fromOffset(20, 64),
					Size = function(): UDim2
						return UDim2.new(1, if showing().button then -164 else -40, 0, 100)
					end,
					BackgroundTransparency = 1,
					FontFace = Theme.sans,
					Text = function(): string
						return showing().say
					end,
					TextSize = 15,
					LineHeight = 1.12,
					TextWrapped = true,
					TextColor3 = Theme.cream,
					TextTransparency = faded,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
				}),
				Button({
					name = "Go",
					anchorPoint = Vector2.new(1, 1),
					position = UDim2.new(1, -16, 1, -18),
					size = UDim2.fromOffset(118, 46),
					text = function(): string
						return showing().button or ""
					end,
					textSize = 16,
					color = function(): Color3
						return Theme.gold
					end,
					textColor = function(): Color3
						return Theme.inkOnGold
					end,
					enabled = function(): boolean
						return props.shown() and showing().button ~= nil
					end,
					hidden = function(): number
						return if showing().button then 0 else 1
					end,
					onTap = props.onButton,
				}),
			}),
		}),
	}) :: ScreenGui
end

return CoachCard
