--!strict
--[[
	Purse — your chips, top left. Tap it to open the shop.

	The number rolls to its new value instead of jumping, the purse bumps when chips
	arrive and shakes when you cannot afford something, and what you just earned
	pops out beside it ("+20"), drifts up and fades.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local packages = ReplicatedStorage:WaitForChild("Packages")
local Ripple = require(packages:WaitForChild("Ripple"))
local Vide = require(packages:WaitForChild("Vide"))

local Button = require(script.Parent.Parent.Ui.Button)
local Sfx = require(script.Parent.Parent.Ui.Sfx)
local Theme = require(script.Parent.Parent.Ui.Theme)
local watch = require(script.Parent.Parent.Ui.watch)

local create = Vide.create
local source = Vide.source

local EARNED_HOLD_SECONDS = 1.1

export type Earned = { amount: number, serial: number } -- serial changes with every payment

export type Props = {
	chips: () -> number,
	earned: () -> Earned?,
	deny: () -> number, -- changes when something could not be afforded
	shown: () -> boolean, -- false slides it off the screen (at a card table)
	enabled: () -> boolean,
	onTap: () -> (),
}

local function Purse(props: Props): Frame
	local rolling, rollingSpring = Ripple.useSpring(props.chips(), Theme.spring.count)
	local away, awaySpring = Ripple.useSpring(if props.shown() then 0 else 1, Theme.spring.slide)
	local pop = source(0)

	local earnedText = source("")
	local earnedScale, earnedScaleSpring = Ripple.useSpring(0, Theme.spring.pop)
	local earnedRise, earnedRiseSpring = Ripple.useSpring(0, Theme.spring.drift)
	local earnedFade, earnedFadeSpring = Ripple.useSpring(1, Theme.spring.fade)
	local showing = 0

	watch(props.chips, function(chips: number)
		rollingSpring:setGoal(chips)
	end)
	watch(props.shown, function(shown: boolean)
		awaySpring:setGoal(if shown then 0 else 1)
	end)
	watch(props.earned, function(earned: Earned?)
		if not earned or earned.amount <= 0 then
			return
		end
		showing += 1
		local mine = showing
		earnedText(("+%d"):format(earned.amount))
		earnedScaleSpring:setPosition(0.3)
		earnedScaleSpring:setGoal(1)
		earnedScaleSpring:impulse(6)
		earnedRiseSpring:setPosition(0)
		earnedRiseSpring:setGoal(-26)
		earnedFadeSpring:setPosition(0)
		earnedFadeSpring:setGoal(0)
		pop(pop() + 1)
		Sfx.play("coin")
		task.delay(EARNED_HOLD_SECONDS, function()
			if showing == mine then
				earnedFadeSpring:setGoal(1)
			end
		end)
	end)

	local function earnedTransparency(): number
		return math.clamp(earnedFade(), 0, 1)
	end

	return create("Frame")({
		Name = "PurseHolder",
		Position = function(): UDim2
			return UDim2.fromOffset(16 - away() * 220, 62)
		end,
		Size = UDim2.fromOffset(150, 49),
		BackgroundTransparency = 1,

		Button({
			name = "Purse",
			size = UDim2.fromScale(1, 1),
			radius = 21,
			color = function(): Color3
				return Theme.night
			end,
			outline = function(): Color3?
				return Theme.gold
			end,
			enabled = props.enabled,
			pop = pop,
			deny = props.deny,
			onTap = function()
				props.onTap()
			end,
			content = function(transparency: () -> number): { Instance }
				return {
					create("Frame")({
						Name = "Chip",
						Position = UDim2.fromOffset(8, 7),
						Size = UDim2.fromOffset(28, 28),
						ZIndex = 2,
						BackgroundColor3 = Theme.gold,
						BackgroundTransparency = transparency,
						create("UICorner")({ CornerRadius = UDim.new(0.5, 0) }),
						create("UIStroke")({ Color = Theme.cream, Thickness = 2, Transparency = transparency }),
						create("TextLabel")({
							Position = UDim2.fromScale(0.15, 0.15),
							Size = UDim2.fromScale(0.7, 0.7),
							BackgroundTransparency = 1,
							FontFace = Theme.serif,
							Text = "3",
							TextScaled = true,
							TextColor3 = Theme.wineDeep,
							TextTransparency = transparency,
						}),
					}),
					create("TextLabel")({
						Name = "Count",
						Position = UDim2.fromOffset(44, 10),
						Size = UDim2.new(1, -78, 0, 22),
						ZIndex = 2,
						BackgroundTransparency = 1,
						FontFace = Theme.sans,
						TextScaled = true,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextColor3 = Theme.cream,
						TextTransparency = transparency,
						Text = function(): string
							return tostring(math.max(0, math.round(rolling())))
						end,
					}),
					create("TextLabel")({
						Name = "Plus",
						Position = UDim2.new(1, -30, 0, 8),
						Size = UDim2.fromOffset(24, 24),
						ZIndex = 2,
						BackgroundTransparency = 1,
						FontFace = Theme.sans,
						Text = "+",
						TextScaled = true,
						TextColor3 = Theme.gold,
						TextTransparency = transparency,
					}),
				}
			end,
		}),

		create("TextLabel")({
			Name = "Earned",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = function(): UDim2
				return UDim2.new(1, 12, 0.5, earnedRise())
			end,
			Size = UDim2.fromOffset(110, 34),
			BackgroundTransparency = 1,
			FontFace = Theme.serif,
			Text = earnedText,
			TextSize = 30,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.gold,
			TextTransparency = earnedTransparency,
			create("UIStroke")({ Color = Theme.black, Thickness = 2, Transparency = earnedTransparency }),
			create("UIScale")({
				Scale = function(): number
					return math.max(earnedScale(), 0)
				end,
			}),
		}),
	}) :: Frame
end

return Purse
