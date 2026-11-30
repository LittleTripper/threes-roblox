--!strict
--[[
	RewardsCard — the daily reward: seven days of chips, a little more each day.

	Drops in like the rules card while the world dims. The days you have had are
	ticked and dimmed, today's stands out and breathes, and the days ahead wait.
	CLAIM pays today's chips (the server decides; this only asks). The claimed day
	bumps, and the button turns into a clock counting down to the next one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Catalog = require(shared:WaitForChild("Catalog"))
local Types = require(shared:WaitForChild("Types"))
local packages = ReplicatedStorage:WaitForChild("Packages")
local Ripple = require(packages:WaitForChild("Ripple"))
local Vide = require(packages:WaitForChild("Vide"))

local Button = require(script.Parent.Parent.Ui.Button)
local Sfx = require(script.Parent.Parent.Ui.Sfx)
local Theme = require(script.Parent.Parent.Ui.Theme)
local watch = require(script.Parent.Parent.Ui.watch)

local create = Vide.create
local source = Vide.source

type DailyRecord = Types.DailyRecord

local CLICK_LOCKOUT = 0.5 -- seconds after it lands before a tap can close it
local TILE_STAGGER = 0.07
local OUT_SECONDS = 0.3
local DAYS = #Catalog.DAILY_CHIPS
local TILE_WIDTH, TILE_GAP = 62, 8

export type Props = {
	open: () -> boolean,
	daily: () -> DailyRecord,
	onClaim: () -> (),
	onClose: () -> (),
}

-- The server's clock, so the day turns over at the same moment for the player and the server.
local function serverSeconds(): number
	return workspace:GetServerTimeNow()
end

local function clock(seconds: number): string
	local left = math.max(0, math.floor(seconds))
	return ("%02d:%02d:%02d"):format(left // 3600, left // 60 % 60, left % 60)
end

local function RewardsCard(props: Props): Frame
	local visible = source(false)
	local now = source(serverSeconds())
	local backdrop, backdropSpring = Ripple.useSpring(0, Theme.spring.fade)
	local drop, dropSpring = Ripple.useSpring(-1, Theme.spring.drop)
	local tilt, tiltSpring = Ripple.useSpring(0, { tension = 160, friction = 10 })
	local breathe, breatheSpring = Ripple.useSpring(1, { tension = 40, friction = 4 })
	local tileShown: { () -> number } = {}
	local tileSprings: { Ripple.Spring<number> } = {}
	for i = 1, DAYS do
		local value, spring = Ripple.useSpring(0, Theme.spring.pop)
		tileShown[i] = value
		tileSprings[i] = spring
	end
	local claimPop = source(0)
	local acceptingTaps = false
	local showing = 0

	-- What claiming now would give: the streak day (1 to 7) and its chips, or nil if today is done.
	local function offer(): (number?, number?)
		return Catalog.dailyOffer(props.daily(), Catalog.dayOf(now()))
	end
	-- The day of the week-long streak to draw as "today": the one on offer, or the one just claimed.
	local function todayIndex(): number
		local streak = offer()
		return streak or math.max(1, props.daily().streak)
	end

	-- the clock ticks only while the card is up
	local ticking = true
	task.spawn(function()
		while ticking do
			if visible() then
				now(serverSeconds())
			end
			task.wait(1)
		end
	end)
	Vide.cleanup(function()
		ticking = false
	end)

	watch(props.open, function(open: boolean)
		showing += 1
		local mine = showing
		if open then
			now(serverSeconds())
			visible(true)
			acceptingTaps = false
			dropSpring:setPosition(-1)
			dropSpring:setGoal(0)
			tiltSpring:setPosition(4)
			tiltSpring:setGoal(0)
			backdropSpring:setGoal(1)
			Sfx.play("whoosh")
			for i, spring in tileSprings do
				spring:setPosition(0)
				spring:setGoal(0)
				task.delay(0.22 + i * TILE_STAGGER, function()
					if showing == mine then
						spring:setGoal(1)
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

	-- today's tile breathes while there is something to claim: a nudge every so often
	task.spawn(function()
		while ticking do
			task.wait(1.4)
			if visible() and offer() ~= nil then
				breatheSpring:impulse(0.5)
			end
		end
	end)

	-- the day just claimed bumps
	local first = true
	watch(function(): number
		return props.daily().day
	end, function()
		if not first and visible() then
			local index = math.max(1, props.daily().streak)
			tileSprings[index]:impulse(5)
			claimPop(claimPop() + 1)
			Sfx.play("pop")
		end
		first = false
	end)

	local function close()
		if acceptingTaps then
			Sfx.play("whoosh")
			props.onClose()
		end
	end

	local rowWidth = DAYS * TILE_WIDTH + (DAYS - 1) * TILE_GAP
	local tiles: { Instance } = {}
	for i = 1, DAYS do
		-- "had": already claimed this week; "today": the one to claim (or just claimed)
		local function had(): boolean
			local streak = offer()
			return if streak then i < streak else i <= props.daily().streak
		end
		local function isToday(): boolean
			return i == todayIndex()
		end
		local function claimable(): boolean
			return isToday() and offer() ~= nil
		end
		table.insert(
			tiles,
			create("Frame")({
				Name = "Day" .. i,
				Position = UDim2.fromOffset((i - 1) * (TILE_WIDTH + TILE_GAP), 0),
				Size = UDim2.fromOffset(TILE_WIDTH, 96),
				BackgroundColor3 = function(): Color3
					return if claimable() then Theme.wineLit elseif had() then Theme.dim else Theme.wineDeep
				end,
				create("UICorner")({ CornerRadius = UDim.new(0, 10) }),
				create("UIStroke")({
					Color = Theme.gold,
					Thickness = 2,
					Transparency = function(): number
						return if isToday() then 0 else 1
					end,
				}),
				create("UIScale")({
					Scale = function(): number
						local size = math.max(tileShown[i](), 0)
						return if claimable() then size * breathe() else size
					end,
				}),
				create("TextLabel")({
					Name = "Day",
					Position = UDim2.fromOffset(0, 6),
					Size = UDim2.new(1, 0, 0, 14),
					BackgroundTransparency = 1,
					FontFace = Theme.sans,
					Text = "DAY " .. i,
					TextSize = 11,
					TextColor3 = function(): Color3
						return if isToday() then Theme.gold else Theme.muted
					end,
				}),
				create("Frame")({
					Name = "Chip",
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 26),
					Size = UDim2.fromOffset(34, 34),
					BackgroundColor3 = function(): Color3
						return if had() then Theme.muted else Theme.gold
					end,
					create("UICorner")({ CornerRadius = UDim.new(0.5, 0) }),
					create("UIStroke")({ Color = Theme.cream, Thickness = 2 }),
					create("TextLabel")({
						Position = UDim2.fromScale(0.15, 0.15),
						Size = UDim2.fromScale(0.7, 0.7),
						BackgroundTransparency = 1,
						FontFace = Theme.serif,
						TextScaled = true,
						TextColor3 = Theme.wineDeep,
						Text = function(): string
							return if had() then "✓" else "3"
						end,
					}),
				}),
				create("TextLabel")({
					Name = "Amount",
					Position = UDim2.new(0, 0, 1, -28),
					Size = UDim2.new(1, 0, 0, 20),
					BackgroundTransparency = 1,
					FontFace = Theme.serif,
					Text = tostring(Catalog.DAILY_CHIPS[i]),
					TextSize = 18,
					TextColor3 = function(): Color3
						return if had() then Theme.muted else Theme.cream
					end,
				}),
			})
		)
	end

	return create("Frame")({
		Name = "Rewards",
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
			Size = UDim2.fromOffset(rowWidth + 56, 312),
			BackgroundColor3 = Theme.night,
			Active = true, -- taps on the card do not fall through to the backdrop

			create("UICorner")({ CornerRadius = UDim.new(0, 18) }),
			create("UIStroke")({ Color = Theme.gold, Thickness = 2, Transparency = 0.3 }),
			create("TextLabel")({
				Name = "Title",
				Position = UDim2.fromOffset(0, 20),
				Size = UDim2.new(1, 0, 0, 36),
				BackgroundTransparency = 1,
				FontFace = Theme.serif,
				Text = "DAILY REWARD",
				TextSize = 28,
				TextColor3 = Theme.gold,
			}),
			Button({
				name = "Close",
				anchorPoint = Vector2.new(1, 0),
				position = UDim2.new(1, -12, 0, 12),
				size = UDim2.fromOffset(38, 40),
				radius = 19,
				lip = 3,
				text = "X",
				textSize = 15,
				color = function(): Color3
					return Theme.wineDeep
				end,
				outline = function(): Color3?
					return Theme.gold
				end,
				enabled = props.open,
				onTap = close,
			}),
			create("TextLabel")({
				Name = "Hint",
				Position = UDim2.fromOffset(0, 58),
				Size = UDim2.new(1, 0, 0, 18),
				BackgroundTransparency = 1,
				FontFace = Theme.sansLight,
				Text = "Come back every day. The reward grows.",
				TextSize = 14,
				TextColor3 = Theme.muted,
			}),
			create("Frame")({
				Name = "Days",
				Position = UDim2.fromOffset(28, 92),
				Size = UDim2.fromOffset(rowWidth, 96),
				BackgroundTransparency = 1,
				tiles,
			}),
			Button({
				name = "Claim",
				anchorPoint = Vector2.new(0.5, 1),
				position = UDim2.new(0.5, 0, 1, -18),
				size = UDim2.fromOffset(250, 64),
				lip = 7,
				textSize = 20,
				text = function(): string
					local _, chips = offer()
					if chips then
						return ("CLAIM  +%d"):format(chips)
					end
					local tomorrow = (Catalog.dayOf(now()) + 1) * Catalog.DAY_SECONDS
					return "NEXT IN " .. clock(tomorrow - now())
				end,
				color = function(): Color3
					return if offer() ~= nil then Theme.gold else Theme.wineLit
				end,
				textColor = function(): Color3
					return if offer() ~= nil then Theme.inkOnGold else Theme.cream
				end,
				pop = claimPop,
				onTap = function()
					if offer() ~= nil then
						props.onClaim()
					else
						close()
					end
				end,
			}),
		}),
	}) :: Frame
end

return RewardsCard
