--!strict
--[[
	ShopScreen — everything the shop and the corner menu draw.

	Always there (away from a card table): your chips, and three buttons under them:
	SHOP, DAILY (gold while today's reward is waiting) and RULES. While the shop is open: a panel that springs up from the bottom
	with tabs, a row of item cards and one big button that says what tapping it will
	do; the name of what you are looking at above it; and a close button.

	This file describes the screen from the state it is given (see Shop/init) and
	reports taps. It decides nothing. How it moves:
	  - the panel rises on a spring and its tabs arrive one after another
	  - cards are dealt out again whenever the tab changes
	  - the big button shakes when you cannot afford something, bumps when you buy
	  - the name of the thing you chose bumps when it changes
	  - a black cover fades over the camera's jump into and out of the showroom
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("Types"))
local packages = ReplicatedStorage:WaitForChild("Packages")
local Ripple = require(packages:WaitForChild("Ripple"))
local Vide = require(packages:WaitForChild("Vide"))

local Button = require(script.Parent.Parent.Ui.Button)
local ItemCard = require(script.Parent.ItemCard)
local Purse = require(script.Parent.Purse)
local RewardsCard = require(script.Parent.Parent.Menu.RewardsCard)
local RulesCard = require(script.Parent.Parent.Menu.RulesCard)
local Theme = require(script.Parent.Parent.Ui.Theme)
local fit = require(script.Parent.Parent.Ui.fit)
local watch = require(script.Parent.Parent.Ui.watch)

local create = Vide.create
local source = Vide.source

local PANEL_HEIGHT = 212
local PANEL_SPARE = 60 -- more panel hanging below the screen, so its bounce never shows a gap
local PANEL_OUT_SECONDS = 0.35 -- the panel is kept until it has sunk out of sight
local MENU_STAGGER = 0.08
local MENU_BUTTONS = 5 -- SHOP, OUTFITS, DAILY, RULES and MUSIC
local SHOW_PAYMENT_SECONDS = 6 -- how long the purse shows at a card table after it is paid

export type Focus = { name: string, detail: string, action: string, strong: boolean }
export type Tab = { key: string, text: string }

export type Props = {
	tabs: { Tab },
	chips: () -> number,
	open: () -> boolean,
	tab: () -> string,
	selected: () -> string?,
	cards: () -> { ItemCard.Card },
	focus: () -> Focus,
	atTable: () -> boolean,
	touring: () -> boolean, -- the first-visit tour has the screen
	covered: () -> boolean,
	rulesOpen: () -> boolean,
	rewardsOpen: () -> boolean,
	daily: () -> Types.DailyRecord,
	dailyWaiting: () -> boolean, -- today's reward has not been claimed
	deal: () -> number,
	denied: () -> number,
	bought: () -> string?,
	earned: () -> Purse.Earned?,
	onOpen: () -> (),
	onClose: () -> (),
	onTab: (key: string) -> (),
	onCard: (id: string) -> (),
	onAction: () -> (),
	onRules: (open: boolean) -> (),
	onRewards: (open: boolean) -> (),
	onClaim: () -> (),
	musicOn: () -> boolean,
	onMusic: () -> (),
	onOutfits: () -> (),
	onPractice: () -> (),
}

local function ShopScreen(props: Props): ScreenGui
	local scale = fit()

	-- the panel: 1 is sunk below the screen, 0 is up
	local sunk, sunkSpring = Ripple.useSpring(1, Theme.spring.drop)
	local panelKept = source(false)
	local cover, coverSpring = Ripple.useSpring(0, Theme.spring.press)
	local titleScale, titleSpring = Ripple.useSpring(1, Theme.spring.pop)
	local boughtCount = source(0)
	-- the big button is only there while it has something to say
	local actionHidden, actionSpring = Ripple.useSpring(1, Theme.spring.slide)

	local tabHidden: { () -> number } = {}
	local tabSprings: { Ripple.Spring<number> } = {}
	for i = 1, #props.tabs do
		local value, spring = Ripple.useSpring(1, Theme.spring.slide)
		tabHidden[i] = value
		tabSprings[i] = spring
	end
	-- the row of menu buttons under the purse
	local menuHidden: { () -> number } = {}
	local menuSprings: { Ripple.Spring<number> } = {}
	for i = 1, MENU_BUTTONS do
		local value, spring = Ripple.useSpring(1, Theme.spring.slide)
		menuHidden[i] = value
		menuSprings[i] = spring
	end

	local opening = 0
	watch(props.open, function(open: boolean)
		opening += 1
		local mine = opening
		if open then
			panelKept(true)
			sunkSpring:setGoal(0)
			for i, spring in tabSprings do
				spring:setPosition(1)
				spring:setGoal(1)
				task.delay(0.1 + i * Theme.STAGGER, function()
					if opening == mine then
						spring:setGoal(0)
					end
				end)
			end
		else
			sunkSpring:setGoal(1)
			task.delay(PANEL_OUT_SECONDS, function()
				if opening == mine then
					panelKept(false)
				end
			end)
		end
	end)
	watch(props.covered, function(covered: boolean)
		coverSpring:setGoal(if covered then 1 else 0)
	end)
	watch(props.selected, function()
		titleSpring:impulse(2)
	end)
	watch(props.bought, function(bought: string?)
		if bought then
			boughtCount(boughtCount() + 1)
		end
	end)

	-- true for a few seconds after chips arrive
	local justPaid = source(false)
	local payments = 0
	watch(props.earned, function(earned: Purse.Earned?)
		if earned then
			payments += 1
			local mine = payments
			justPaid(true)
			task.delay(SHOW_PAYMENT_SECONDS, function()
				if payments == mine then
					justPaid(false)
				end
			end)
		end
	end)

	local function menuShown(): boolean
		return not props.atTable() and not props.open() and not props.touring()
	end
	local menuChange = 0
	watch(menuShown, function(shown: boolean)
		menuChange += 1
		local mine = menuChange
		for i, spring in menuSprings do
			task.delay(if shown then i * MENU_STAGGER else 0, function()
				if menuChange == mine then
					spring:setGoal(if shown then 0 else 1)
				end
			end)
		end
	end)

	local function menuButton(
		index: number,
		name: string,
		text: string | (() -> string),
		onTap: () -> (),
		lit: (() -> boolean)?
	): Frame
		local function isLit(): boolean
			return if lit then lit() else false
		end
		return Button({
			name = name,
			position = UDim2.fromOffset(16 + (index - 1) * 98, 118),
			size = UDim2.fromOffset(90, 43),
			text = text,
			textSize = 14,
			radius = 14,
			-- gold when it has something waiting for you
			color = function(): Color3
				return if isLit() then Theme.gold else Theme.wineDeep
			end,
			textColor = function(): Color3
				return if isLit() then Theme.inkOnGold else Theme.cream
			end,
			outline = function(): Color3?
				return Theme.gold
			end,
			hidden = menuHidden[index],
			enabled = menuShown,
			onTap = onTap,
		})
	end

	local tabButtons: { Instance } = {}
	for i, tab in props.tabs do
		local function chosen(): boolean
			return props.tab() == tab.key
		end
		table.insert(
			tabButtons,
			Button({
				name = "Tab_" .. tab.key,
				layoutOrder = i,
				size = UDim2.fromOffset(math.max(96, #tab.text * 11 + 36), 43), -- wide enough for one line
				text = tab.text,
				textSize = 13,
				radius = 18,
				lip = 4,
				quiet = true, -- the screen plays the tab sound when the tab really changes
				color = function(): Color3
					return if chosen() then Theme.gold else Theme.wineDeep
				end,
				textColor = function(): Color3
					return if chosen() then Theme.inkOnGold else Theme.cream
				end,
				held = chosen,
				hidden = tabHidden[i],
				onTap = function()
					props.onTab(tab.key)
				end,
			})
		)
	end

	local function actionText(): string
		return props.focus().action
	end
	-- it keeps its last words while it leaves, so it does not go blank on the way out
	local actionShown = source("")
	watch(actionText, function(text: string)
		if text ~= "" then
			actionShown(text)
		end
		actionSpring:setGoal(if text == "" then 1 else 0)
	end)

	return create("ScreenGui")({
		Name = "ThreesShop",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5,

		-- everything is laid out for a 1000 x 620 window and scaled to the real one;
		-- the frame is made larger by the same amount, so it still spans the screen
		create("Frame")({
			Name = "Fit",
			Size = function(): UDim2
				return UDim2.fromScale(1 / scale(), 1 / scale())
			end,
			BackgroundTransparency = 1,
			create("UIScale")({ Scale = scale }),

			Purse({
				chips = props.chips,
				earned = props.earned,
				deny = props.denied,
				shown = function(): boolean
					-- at a table the purse steps aside, and steps back in to show a payment
					return not props.touring() and (not props.atTable() or justPaid())
				end,
				enabled = menuShown,
				onTap = props.onOpen,
			}),
			menuButton(1, "Shop", "SHOP", props.onOpen),
			menuButton(2, "OutfitsButton", "OUTFITS", props.onOutfits),
			menuButton(3, "DailyButton", "DAILY", function()
				props.onRewards(true)
			end, props.dailyWaiting),
			menuButton(4, "RulesButton", "RULES", function()
				props.onRules(true)
			end),
			menuButton(5, "MusicButton", function(): string
				return if props.musicOn() then "MUSIC" else "MUTED"
			end, props.onMusic),

			create("Frame")({
				Name = "Open",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Visible = panelKept,

				-- what you are looking at: above the panel on the right, over the button it explains
				create("Frame")({
					Name = "Focus",
					AnchorPoint = Vector2.new(1, 1),
					Position = function(): UDim2
						return UDim2.new(1, -16, 1, -(PANEL_HEIGHT + 10) + sunk() * (PANEL_HEIGHT + 90))
					end,
					Size = UDim2.fromOffset(320, 66),
					BackgroundTransparency = 1,
					create("TextLabel")({
						Name = "Name",
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.fromScale(1, 0),
						Size = UDim2.new(1, 0, 0, 40),
						BackgroundTransparency = 1,
						FontFace = Theme.serif,
						TextScaled = true,
						TextXAlignment = Enum.TextXAlignment.Right,
						TextColor3 = Theme.cream,
						TextStrokeTransparency = 0.5,
						Text = function(): string
							return props.focus().name
						end,
						create("UIScale")({ Scale = titleScale }),
					}),
					create("TextLabel")({
						Name = "Detail",
						Position = UDim2.fromOffset(0, 46),
						Size = UDim2.new(1, 0, 0, 16),
						BackgroundTransparency = 1,
						FontFace = Theme.sans,
						TextScaled = true,
						TextXAlignment = Enum.TextXAlignment.Right,
						TextColor3 = Theme.gold,
						Text = function(): string
							return props.focus().detail
						end,
					}),
				}),

				Button({
					name = "Close",
					anchorPoint = Vector2.new(1, 0),
					position = UDim2.new(1, -16, 0, 60),
					size = UDim2.fromOffset(48, 53),
					radius = 23,
					text = "X",
					textSize = 18,
					color = function(): Color3
						return Theme.night
					end,
					outline = function(): Color3?
						return Theme.gold
					end,
					hidden = sunk,
					enabled = props.open,
					onTap = props.onClose,
				}),

				create("Frame")({
					Name = "Panel",
					AnchorPoint = Vector2.new(0, 1),
					Position = function(): UDim2
						return UDim2.new(0, 0, 1, PANEL_SPARE + sunk() * (PANEL_HEIGHT + 24))
					end,
					Size = UDim2.new(1, 0, 0, PANEL_HEIGHT + PANEL_SPARE),
					BackgroundColor3 = Theme.night,
					BackgroundTransparency = 0.1,
					Active = true,

					create("UIPadding")({ PaddingBottom = UDim.new(0, PANEL_SPARE) }),
					create("Frame")({
						Name = "Edge",
						Size = UDim2.new(1, 0, 0, 2),
						BackgroundColor3 = Theme.gold,
						BackgroundTransparency = 0.4,
					}),
					create("Frame")({
						Name = "Tabs",
						Position = UDim2.fromOffset(16, 10),
						Size = UDim2.new(1, -32, 0, 44),
						BackgroundTransparency = 1,
						create("UIListLayout")({
							FillDirection = Enum.FillDirection.Horizontal,
							Padding = UDim.new(0, 8),
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
						tabButtons,
					}),
					create("ScrollingFrame")({
						Name = "Cards",
						Position = UDim2.fromOffset(16, 62),
						Size = UDim2.new(1, -236, 0, 138),
						BackgroundTransparency = 1,
						ScrollBarThickness = 3,
						ScrollBarImageColor3 = Theme.gold,
						ScrollingDirection = Enum.ScrollingDirection.X,
						AutomaticCanvasSize = Enum.AutomaticSize.X,
						CanvasSize = UDim2.new(),
						create("UIListLayout")({
							FillDirection = Enum.FillDirection.Horizontal,
							Padding = UDim.new(0, 10),
							SortOrder = Enum.SortOrder.LayoutOrder,
							VerticalAlignment = Enum.VerticalAlignment.Center,
						}),
						create("UIPadding")({ PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }),
						Vide.indexes(props.cards, function(card: () -> ItemCard.Card, index: number)
							return ItemCard({
								index = index,
								card = card,
								selected = props.selected,
								deal = props.deal,
								bought = props.bought,
								onPick = props.onCard,
							})
						end),
					}),
					Button({
						name = "Action",
						anchorPoint = Vector2.new(1, 0),
						position = UDim2.new(1, -16, 0, 92),
						size = UDim2.fromOffset(196, 73),
						radius = 14,
						lip = 7,
						text = actionShown,
						textSize = 22,
						hidden = actionHidden,
						color = function(): Color3
							return if props.focus().strong then Theme.gold else Theme.wineLit
						end,
						textColor = function(): Color3
							return if props.focus().strong then Theme.inkOnGold else Theme.cream
						end,
						enabled = function(): boolean
							return props.open() and actionText() ~= ""
						end,
						pop = boughtCount,
						deny = props.denied,
						onTap = props.onAction,
					}),
				}),
			}),

			RewardsCard({
				open = props.rewardsOpen,
				daily = props.daily,
				onClaim = props.onClaim,
				onClose = function()
					props.onRewards(false)
				end,
			}),
			RulesCard({
				open = props.rulesOpen,
				onClose = function()
					props.onRules(false)
				end,
				onPractice = props.onPractice,
			}),
		}),

		create("Frame")({
			Name = "Cover",
			Size = UDim2.fromScale(1, 1),
			ZIndex = 50,
			BackgroundColor3 = Theme.black,
			BackgroundTransparency = function(): number
				return 1 - math.clamp(cover(), 0, 1)
			end,
		}),
	}) :: ScreenGui
end

return ShopScreen
