--!strict
--[[
	TableOptions — the buttons in the bottom-right corner while you sit at a table.

	Before a deal, the two choices the table makes together:

		HOUSE PLAYERS  ON     the house animals take every empty seat
		HOUSE PLAYERS  OFF    friends only; the deal needs two of you
		PERKS  ON / OFF       whether perks (see shared/Perks) may be used in the game

	Anyone seated may change them. The server holds the answers, so this only shows
	what the server last said and asks it to change.

	During a game, when perks are on and you have one to use:

		PEEK · 40             look at one of your own face-down cards, once a game
]]

local Players = game:GetService("Players")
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

export type Props = {
	shown: () -> boolean,
	houseFills: () -> boolean,
	perks: () -> boolean,
	peek: () -> string?, -- what the peek button says, when there is a peek to offer
	onToggle: () -> (),
	onPerks: () -> (),
	onPeek: () -> (),
}

local function TableOptionsScreen(props: Props): ScreenGui
	local scale = fit()
	local hidden, hiddenSpring = Ripple.useSpring(1, Theme.spring.slide)
	local pop = source(0)
	local peekHidden, peekSpring = Ripple.useSpring(1, Theme.spring.slide)
	watch(props.shown, function(shown: boolean)
		hiddenSpring:setGoal(if shown then 0 else 1)
	end)
	local function peekOffered(): boolean
		return props.peek() ~= nil
	end
	watch(peekOffered, function(offered: boolean)
		peekSpring:setGoal(if offered then 0 else 1)
	end)
	-- a small bump when the answer changes, whoever at the table changed it
	watch(props.houseFills, function()
		pop(pop() + 1)
	end)

	return create("ScreenGui")({
		Name = "ThreesTableOptions",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 4,

		create("Frame")({
			Name = "Fit",
			Size = function(): UDim2
				return UDim2.fromScale(1 / scale(), 1 / scale())
			end,
			BackgroundTransparency = 1,
			create("UIScale")({ Scale = scale }),

			Button({
				name = "HousePlayers",
				anchorPoint = Vector2.new(1, 1),
				position = UDim2.new(1, -16, 1, -14),
				size = UDim2.fromOffset(214, 44),
				text = function(): string
					return if props.houseFills() then "HOUSE PLAYERS  ON" else "HOUSE PLAYERS  OFF"
				end,
				textSize = 14,
				radius = 14,
				lip = 4,
				color = function(): Color3
					return if props.houseFills() then Theme.gold else Theme.wineDeep
				end,
				textColor = function(): Color3
					return if props.houseFills() then Theme.inkOnGold else Theme.cream
				end,
				outline = function(): Color3?
					return Theme.gold
				end,
				hidden = hidden,
				enabled = props.shown,
				pop = pop,
				onTap = props.onToggle,
			}),
			Button({
				name = "Perks",
				anchorPoint = Vector2.new(1, 1),
				position = UDim2.new(1, -238, 1, -14),
				size = UDim2.fromOffset(136, 44),
				text = function(): string
					return if props.perks() then "PERKS  ON" else "PERKS  OFF"
				end,
				textSize = 14,
				radius = 14,
				lip = 4,
				color = function(): Color3
					return if props.perks() then Theme.gold else Theme.wineDeep
				end,
				textColor = function(): Color3
					return if props.perks() then Theme.inkOnGold else Theme.cream
				end,
				outline = function(): Color3?
					return Theme.gold
				end,
				hidden = hidden,
				enabled = props.shown,
				onTap = props.onPerks,
			}),
			Button({
				name = "Peek",
				anchorPoint = Vector2.new(1, 1),
				position = UDim2.new(1, -16, 1, -14),
				size = UDim2.fromOffset(150, 44),
				text = function(): string
					return props.peek() or ""
				end,
				textSize = 14,
				radius = 14,
				lip = 4,
				color = function(): Color3
					return Theme.wineDeep
				end,
				textColor = function(): Color3
					return Theme.cream
				end,
				outline = function(): Color3?
					return Theme.gold
				end,
				hidden = peekHidden,
				enabled = peekOffered,
				onTap = props.onPeek,
			}),
		}),
	}) :: ScreenGui
end

local TableOptions = {}

local shown = source(false)
local houseFills = source(true)
local perks = source(true)
local peek = source(nil :: string?)
local mounted = false
local toggleHouse: ((wanted: boolean) -> ())? = nil
local togglePerks: ((wanted: boolean) -> ())? = nil
local askPeek: (() -> ())? = nil

local function mount()
	if mounted then
		return
	end
	mounted = true
	Vide.mount(function()
		return TableOptionsScreen({
			shown = shown,
			houseFills = houseFills,
			perks = perks,
			peek = peek,
			onToggle = function()
				if toggleHouse then
					toggleHouse(not houseFills())
				end
			end,
			onPerks = function()
				if togglePerks then
					togglePerks(not perks())
				end
			end,
			onPeek = function()
				if askPeek then
					askPeek()
				end
			end,
		})
	end, Players.LocalPlayer:WaitForChild("PlayerGui"))
end

-- Shows the table's choices as the server last gave them, while it waits for a deal.
function TableOptions.show(
	fills: boolean,
	perksOn: boolean,
	onHouse: (wanted: boolean) -> (),
	onPerks: (wanted: boolean) -> ()
)
	houseFills(fills)
	perks(perksOn)
	toggleHouse, togglePerks = onHouse, onPerks
	peek(nil)
	shown(true)
	mount()
end

-- Offers a peek during a game (`label` is what the button says), or takes the offer away.
function TableOptions.offerPeek(label: string?, onPeek: (() -> ())?)
	askPeek = onPeek
	peek(label)
	if label then
		mount()
	end
end

function TableOptions.hide()
	shown(false)
end

return TableOptions
