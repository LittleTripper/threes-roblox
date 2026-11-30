--!strict
--[[
	TableOptions — the one choice made before a deal: who plays the empty seats.

	A single button in the bottom-right corner, shown only while you sit at a table
	that is waiting for a game:

		HOUSE PLAYERS  ON     the house animals take every empty seat
		HOUSE PLAYERS  OFF    friends only; the deal needs two of you

	Anyone seated may change it. The server holds the answer, so this only shows what
	the server last said and asks it to change.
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
	onToggle: () -> (),
}

local function TableOptionsScreen(props: Props): ScreenGui
	local scale = fit()
	local hidden, hiddenSpring = Ripple.useSpring(1, Theme.spring.slide)
	local pop = source(0)
	watch(props.shown, function(shown: boolean)
		hiddenSpring:setGoal(if shown then 0 else 1)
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
		}),
	}) :: ScreenGui
end

local TableOptions = {}

local shown = source(false)
local houseFills = source(true)
local mounted = false

-- Shows the choice as the server last gave it; `waiting` is false once a game is on.
function TableOptions.show(waiting: boolean, fills: boolean, onToggle: (wanted: boolean) -> ())
	houseFills(fills)
	shown(waiting)
	if not mounted then
		mounted = true
		Vide.mount(function()
			return TableOptionsScreen({
				shown = shown,
				houseFills = houseFills,
				onToggle = function()
					onToggle(not houseFills())
				end,
			})
		end, Players.LocalPlayer:WaitForChild("PlayerGui"))
	end
end

function TableOptions.hide()
	shown(false)
end

return TableOptions
