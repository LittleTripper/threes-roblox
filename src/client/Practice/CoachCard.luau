--!strict
--[[
	CoachCard — the house animal talking you through a practice game.

	A speech panel in the top-left corner: the animal's face and name, and what it is
	saying, which appears a letter at a time with a little voice, the way characters
	talk in cosy games. Tapping the panel shows the rest at once. When the animal is
	only talking, the panel carries a button to go on. A move that needs a reason gets
	one: once the animal has said what to do, a "why" box opens under the speech.

	`onTalk` is called over and over while words are appearing (so the animal at the
	table can bob its head), and `onSpoken` once when a speech has been said in full.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local packages = ReplicatedStorage:WaitForChild("Packages")
local Ripple = require(packages:WaitForChild("Ripple"))
local Vide = require(packages:WaitForChild("Vide"))
local Looks = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Looks"))

local Button = require(script.Parent.Parent.Ui.Button)
local ModelWindow = require(script.Parent.Parent.Ui.ModelWindow)
local Sfx = require(script.Parent.Parent.Ui.Sfx)
local Theme = require(script.Parent.Parent.Ui.Theme)
local fit = require(script.Parent.Parent.Ui.fit)
local watch = require(script.Parent.Parent.Ui.watch)

local create = Vide.create
local source = Vide.source

local WIDTH, HEIGHT = 480, 186
local WHY_HEIGHT = 98 -- the box that opens under the speech with the reason for a move
local FACE = 86 -- pixels across the animal's picture
local LETTERS_PER_SECOND = 34
local PAUSES = { ["."] = 0.22, ["!"] = 0.22, ["?"] = 0.22, [","] = 0.1, [":"] = 0.14 } -- seconds after a mark
local VOICE_EVERY = 2 -- one sound for every so many letters
local TALK_BEAT = 0.4 -- seconds between calls to onTalk while speaking
-- The voice goes up and down with the letters: vowels sit higher, the rest lower.
local VOWEL_PITCH = { a = 1.12, e = 1.22, i = 1.34, o = 1.0, u = 0.92 }
local OTHER_PITCH = 0.84

export type Words = { title: string, say: string, why: string?, button: string?, step: number, of: number }

export type Props = {
	shown: () -> boolean,
	words: () -> Words,
	speaker: string, -- the character item whose face is shown
	speakerName: string,
	onButton: () -> (),
	onTalk: () -> (),
	onSpoken: (step: number) -> (),
}

local function pitchOf(letter: string): number
	local lower = string.lower(letter)
	-- a little of each letter's own colour, so no two words sound the same
	local own = (string.byte(lower) % 5 - 2) * 0.02
	return (VOWEL_PITCH[lower] or OTHER_PITCH) + own
end

local function face(id: string): Instance?
	local folder = ReplicatedStorage:FindFirstChild(Looks.PORTRAITS)
	local animal = folder and folder:FindFirstChild(id)
	if animal and animal:IsA("Model") then
		return ModelWindow(animal:Clone(), Vector3.new(0.6, 4.7, -7.4), Vector3.new(0, 4.3, 0))
	end
	return nil
end

local function CoachCard(props: Props): ScreenGui
	local scale = fit()
	local hidden, hiddenSpring = Ripple.useSpring(1, Theme.spring.slide)
	local bump, bumpSpring = Ripple.useSpring(0, Theme.spring.pop)
	local showing = source(props.words())
	local letters = source(0) -- how many letters of the speech are on show
	local why, whySpring = Ripple.useSpring(0, Theme.spring.pop) -- 0 shut, 1 open
	local speech = 0 -- changes with every new speech, so an old one stops typing

	local function finish(words: Words, mine: number)
		if speech == mine then
			speech += 1 -- stops the typing loop
			letters(utf8.len(words.say) or #words.say)
			if words.why then
				whySpring:setGoal(1)
				Sfx.play("pop", { speed = 0.85 })
			end
			props.onSpoken(words.step)
		end
	end

	local function speak(words: Words)
		speech += 1
		local mine = speech
		showing(words)
		letters(0)
		whySpring:setGoal(0)
		bumpSpring:impulse(-60)
		task.spawn(function()
			local total = utf8.len(words.say) or #words.say
			local sinceTalk, spoken = TALK_BEAT, 0
			for at = 1, total do
				if speech ~= mine then
					return
				end
				letters(at)
				local offset = utf8.offset(words.say, at) or at
				local letter = string.sub(words.say, offset, offset)
				if string.match(letter, "%w") then
					spoken += 1
					if spoken % VOICE_EVERY == 1 then
						Sfx.play("voice", { speed = pitchOf(letter) })
					end
				end
				local waited = task.wait(1 / LETTERS_PER_SECOND + (PAUSES[letter] or 0))
				sinceTalk += waited
				if sinceTalk >= TALK_BEAT then
					sinceTalk = 0
					props.onTalk()
				end
			end
			finish(words, mine)
		end)
	end

	watch(props.shown, function(shown: boolean)
		hiddenSpring:setGoal(if shown then 0 else 1)
		if not shown then
			speech += 1
		end
	end)
	watch(props.words, function(words: Words)
		if props.shown() or words.say ~= "" then
			speak(words)
		end
	end)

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

			create("TextButton")({
				Name = "Card",
				Position = function(): UDim2
					return UDim2.fromOffset(18 - (WIDTH + 40) * hidden(), 18 + bump())
				end,
				Size = function(): UDim2
					return UDim2.fromOffset(WIDTH, HEIGHT + WHY_HEIGHT * math.clamp(why(), 0, 1.1))
				end,
				ClipsDescendants = true,
				BackgroundColor3 = Theme.night,
				BackgroundTransparency = 0.06,
				AutoButtonColor = false,
				Text = "",
				Visible = function(): boolean
					return hidden() < 0.98
				end,
				-- a tap anywhere on the panel shows the rest of the speech at once
				Activated = function()
					finish(showing(), speech)
				end,
				create("UICorner")({ CornerRadius = UDim.new(0, 18) }),
				create("UIStroke")({
					Color = Theme.gold,
					Thickness = 2,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),

				create("Frame")({
					Name = "Face",
					Position = UDim2.fromOffset(16, 16),
					Size = UDim2.fromOffset(FACE, FACE),
					BackgroundColor3 = Theme.wineDeep,
					ClipsDescendants = true,
					create("UICorner")({ CornerRadius = UDim.new(0.5, 0) }),
					create("UIStroke")({ Color = Theme.gold, Thickness = 2 }),
					face(props.speaker),
				}),
				create("TextLabel")({
					Name = "Name",
					Position = UDim2.fromOffset(8, 16 + FACE + 8),
					Size = UDim2.fromOffset(FACE + 16, 22),
					BackgroundTransparency = 1,
					FontFace = Theme.serif,
					Text = string.upper(props.speakerName),
					TextSize = 17,
					TextColor3 = Theme.gold,
				}),
				create("TextLabel")({
					Name = "Progress",
					Position = UDim2.fromOffset(8, HEIGHT - 28),
					Size = UDim2.fromOffset(FACE + 16, 14),
					BackgroundTransparency = 1,
					FontFace = Theme.sans,
					Text = function(): string
						local words = showing()
						return ("%d OF %d"):format(words.step, words.of)
					end,
					TextSize = 11,
					TextColor3 = Theme.muted,
				}),

				create("TextLabel")({
					Name = "Title",
					Position = UDim2.fromOffset(FACE + 36, 16),
					Size = UDim2.new(1, -(FACE + 56), 0, 18),
					BackgroundTransparency = 1,
					FontFace = Theme.sans,
					Text = function(): string
						return showing().title
					end,
					TextSize = 13,
					TextColor3 = Theme.gold,
					TextXAlignment = Enum.TextXAlignment.Left,
				}),
				create("TextLabel")({
					Name = "Say",
					Position = UDim2.fromOffset(FACE + 36, 40),
					Size = function(): UDim2
						return UDim2.new(1, -(FACE + 56), 0, if showing().button then 84 else 130)
					end,
					BackgroundTransparency = 1,
					FontFace = Theme.sans,
					Text = function(): string
						return showing().say
					end,
					MaxVisibleGraphemes = letters,
					TextSize = 16,
					LineHeight = 1.12,
					TextWrapped = true,
					TextColor3 = Theme.cream,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextYAlignment = Enum.TextYAlignment.Top,
				}),
				create("Frame")({
					Name = "Why",
					Position = UDim2.fromOffset(16, HEIGHT - 6),
					Size = UDim2.fromOffset(WIDTH - 32, WHY_HEIGHT - 10),
					BackgroundColor3 = Theme.gold,
					BackgroundTransparency = 0.86,
					Visible = function(): boolean
						return why() > 0.02
					end,
					create("UICorner")({ CornerRadius = UDim.new(0, 12) }),
					create("UIStroke")({ Color = Theme.gold, Thickness = 1.5, Transparency = 0.35 }),
					create("TextLabel")({
						Name = "Label",
						Position = UDim2.fromOffset(14, 8),
						Size = UDim2.new(1, -28, 0, 14),
						BackgroundTransparency = 1,
						FontFace = Theme.sans,
						Text = "WHY",
						TextSize = 12,
						TextColor3 = Theme.gold,
						TextXAlignment = Enum.TextXAlignment.Left,
					}),
					create("TextLabel")({
						Name = "Text",
						Position = UDim2.fromOffset(14, 24),
						Size = UDim2.new(1, -28, 1, -30),
						BackgroundTransparency = 1,
						FontFace = Theme.sans,
						Text = function(): string
							return showing().why or ""
						end,
						TextSize = 14,
						LineHeight = 1.1,
						TextWrapped = true,
						TextColor3 = Theme.cream,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextYAlignment = Enum.TextYAlignment.Top,
					}),
				}),
				Button({
					name = "Go",
					anchorPoint = Vector2.new(1, 0),
					position = UDim2.new(1, -16, 0, HEIGHT - 58),
					size = UDim2.fromOffset(124, 44),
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
