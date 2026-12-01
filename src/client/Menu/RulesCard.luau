--!strict
--[[
	RulesCard — how to play, on one card.

	Drops in from the top with a small bounce while the world dims behind it; the
	three special cards pop in one after another; GOT IT (or a tap on the dimmed
	world) sends it away. Taps are ignored for a moment after it lands, so a tap
	meant for whatever was there before does not close it at once.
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

local CLICK_LOCKOUT = 0.5 -- seconds after it lands before a tap can close it
local ROW_STAGGER = 0.14
local OUT_SECONDS = 0.3

-- the three cards with a power: the same words as the board by the club door
local SPECIALS = {
	{ rank = "2", word = "ANY", line = "Goes on anything.", color = Color3.fromRGB(86, 176, 140) },
	{ rank = "7", word = "LOWER", line = "The next card must be 7 or lower.", color = Color3.fromRGB(96, 196, 176) },
	{ rank = "10", word = "CLEAR", line = "Clears the pile. Go again.", color = Color3.fromRGB(232, 150, 60) },
}
local LINES = {
	"Play a card as high as the pile's top card, or higher.",
	"Can't? You must take the whole pile into your hand.",
	"Four of the same number in a row clear the pile too.",
	"Play out your hand, then your 3 saved cards, then your",
	"3 face-down cards. The first player with none left wins.",
}

export type Props = {
	open: () -> boolean,
	onClose: () -> (),
	onPractice: () -> (), -- play the guided practice game
}

local function RulesCard(props: Props): Frame
	local visible = source(false)
	local backdrop, backdropSpring = Ripple.useSpring(0, Theme.spring.fade)
	local drop, dropSpring = Ripple.useSpring(-1, Theme.spring.drop) -- -1 above the screen, 0 in place, 1 below
	local tilt, tiltSpring = Ripple.useSpring(0, { tension = 160, friction = 10 })
	local rowShown: { () -> number } = {}
	local rowSprings: { Ripple.Spring<number> } = {}
	for i = 1, #SPECIALS do
		local value, spring = Ripple.useSpring(0, Theme.spring.pop)
		rowShown[i] = value
		rowSprings[i] = spring
	end
	local acceptingTaps = false
	local showing = 0

	watch(props.open, function(open: boolean)
		showing += 1
		local mine = showing
		if open then
			visible(true)
			acceptingTaps = false
			dropSpring:setPosition(-1)
			dropSpring:setGoal(0)
			tiltSpring:setPosition(-5)
			tiltSpring:setGoal(0)
			backdropSpring:setGoal(1)
			Sfx.play("whoosh")
			for i, spring in rowSprings do
				spring:setPosition(0)
				spring:setGoal(0)
				task.delay(0.25 + i * ROW_STAGGER, function()
					if showing == mine then
						spring:setGoal(1)
						Sfx.play("pop", { speed = 0.9 + i * 0.12 })
					end
				end)
			end
			task.delay(CLICK_LOCKOUT, function()
				acceptingTaps = showing == mine
			end)
		elseif visible() then
			acceptingTaps = false
			dropSpring:setGoal(1.2)
			backdropSpring:setGoal(0)
			task.delay(OUT_SECONDS, function()
				if showing == mine then
					visible(false)
				end
			end)
		end
	end)

	local function close()
		if acceptingTaps then
			Sfx.play("whoosh")
			props.onClose()
		end
	end

	local rows: { Instance } = {}
	for i, special in SPECIALS do
		table.insert(
			rows,
			create("Frame")({
				Name = "Special" .. special.rank,
				Position = UDim2.fromOffset(28 + (i - 1) * 148, 84),
				Size = UDim2.fromOffset(132, 150),
				BackgroundTransparency = 1,
				create("UIScale")({
					Scale = function(): number
						return math.max(rowShown[i](), 0)
					end,
				}),
				create("Frame")({
					Name = "Card",
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.fromScale(0.5, 0),
					Size = UDim2.fromOffset(74, 100),
					BackgroundColor3 = Theme.cream,
					create("UICorner")({ CornerRadius = UDim.new(0, 8) }),
					create("TextLabel")({
						Size = UDim2.new(1, 0, 1, -26),
						BackgroundTransparency = 1,
						FontFace = Theme.serif,
						Text = special.rank,
						TextSize = 40,
						TextColor3 = Theme.inkOnGold,
					}),
					create("TextLabel")({
						Name = "Word",
						AnchorPoint = Vector2.new(0.5, 1),
						Position = UDim2.new(0.5, 0, 1, -6),
						Size = UDim2.new(1, -12, 0, 18),
						BackgroundColor3 = special.color,
						FontFace = Theme.sans,
						Text = special.word,
						TextSize = 11,
						TextColor3 = Theme.inkOnGold,
						create("UICorner")({ CornerRadius = UDim.new(0, 4) }),
					}),
				}),
				create("TextLabel")({
					Name = "Line",
					Position = UDim2.fromOffset(0, 108),
					Size = UDim2.new(1, 0, 0, 34),
					BackgroundTransparency = 1,
					FontFace = Theme.sansLight,
					Text = special.line,
					TextSize = 13,
					TextWrapped = true,
					TextColor3 = Theme.cream,
				}),
			})
		)
	end
	local lines: { Instance } = {}
	for i, line in LINES do
		table.insert(
			lines,
			create("TextLabel")({
				Position = UDim2.fromOffset(28, 238 + (i - 1) * 24),
				Size = UDim2.new(1, -56, 0, 20),
				BackgroundTransparency = 1,
				FontFace = Theme.sansLight,
				Text = line,
				TextSize = 15,
				TextColor3 = Theme.muted,
			})
		)
	end

	return create("Frame")({
		Name = "Rules",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = visible,
		ZIndex = 30,

		create("TextButton")({
			Name = "Backdrop",
			Size = UDim2.fromScale(1, 1),
			AutoButtonColor = false,
			Text = "",
			BackgroundColor3 = Theme.black,
			BackgroundTransparency = function(): number
				return 1 - 0.55 * math.clamp(backdrop(), 0, 1)
			end,
			Activated = close,
		}),

		create("Frame")({
			Name = "Card",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = function(): UDim2
				return UDim2.fromScale(0.5, 0.5 + drop() * 0.9)
			end,
			Rotation = tilt,
			Size = UDim2.fromOffset(500, 440),
			BackgroundColor3 = Theme.night,
			Active = true, -- taps on the card do not fall through to the backdrop

			create("UICorner")({ CornerRadius = UDim.new(0, 18) }),
			create("UIStroke")({ Color = Theme.gold, Thickness = 2, Transparency = 0.3 }),
			create("TextLabel")({
				Name = "Title",
				Position = UDim2.fromOffset(0, 22),
				Size = UDim2.new(1, 0, 0, 38),
				BackgroundTransparency = 1,
				FontFace = Theme.serif,
				Text = "HOW TO PLAY",
				TextSize = 30,
				TextColor3 = Theme.gold,
			}),
			rows,
			lines,
			Button({
				name = "Practice",
				anchorPoint = Vector2.new(1, 1),
				position = UDim2.new(0.5, -8, 1, -18),
				size = UDim2.fromOffset(190, 56),
				text = "PRACTICE",
				textSize = 20,
				color = function(): Color3
					return Theme.wineDeep
				end,
				outline = function(): Color3?
					return Theme.gold
				end,
				enabled = props.open,
				onTap = props.onPractice,
			}),
			Button({
				name = "GotIt",
				anchorPoint = Vector2.new(0, 1),
				position = UDim2.new(0.5, 8, 1, -18),
				size = UDim2.fromOffset(190, 56),
				text = "GOT IT",
				textSize = 20,
				color = function(): Color3
					return Theme.gold
				end,
				textColor = function(): Color3
					return Theme.inkOnGold
				end,
				quiet = true,
				onTap = close,
			}),
		}),
	}) :: Frame
end

return RulesCard
