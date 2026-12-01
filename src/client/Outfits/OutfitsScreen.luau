--!strict
--[[
	OutfitsScreen — the outfit shop's panel.

	Down the right of the screen, so your avatar stays in view on the left: a row of
	shelves (HATS, HAIR, ...), eight items from the Roblox catalogue at a time, and
	under them what you can do with the one you picked: TRY ON (or TAKE OFF), and BUY
	for its price in Robux. What you try on lasts for this visit; buying keeps it on
	your Roblox account.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local packages = ReplicatedStorage:WaitForChild("Packages")
local Ripple = require(packages:WaitForChild("Ripple"))
local Vide = require(packages:WaitForChild("Vide"))
local OutfitList = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("OutfitList"))

local Button = require(script.Parent.Parent.Ui.Button)
local Shelf = require(script.Parent.Shelf)
local Theme = require(script.Parent.Parent.Ui.Theme)
local fit = require(script.Parent.Parent.Ui.fit)
local watch = require(script.Parent.Parent.Ui.watch)

local action = Vide.action
local create = Vide.create

type Item = Shelf.Item

local WIDTH, HEIGHT = 592, 500 -- short enough for a phone held sideways at the smallest scale
local COLUMNS, ROWS = 4, 2
local PER_PAGE = COLUMNS * ROWS
local TILE = Vector2.new(132, 134)
local TILE_GAP = 8
local GRID_TOP = 102
local ROBUX = "R$ " -- written out: the game's font has no Robux sign

export type Props = {
	open: () -> boolean,
	shelf: () -> string,
	items: () -> { Item }, -- the items on show: this page of the shelf
	page: () -> number,
	hasNext: () -> boolean,
	loading: () -> boolean,
	selected: () -> Item?,
	worn: () -> { [number]: boolean },
	owned: () -> { [number]: boolean }, -- items you already have on your Roblox account
	onShelf: (key: string) -> (),
	onSearch: (words: string) -> (),
	onPick: (item: Item) -> (),
	onPage: (step: number) -> (),
	onTry: () -> (),
	onBuy: () -> (),
	onReset: () -> (),
	onClose: () -> (),
}

local function priceOf(item: Item): string
	return if item.price <= 0 then "FREE" else ROBUX .. tostring(item.price)
end

local function Tile(props: Props, index: number): Instance
	local function item(): Item?
		return props.items()[index]
	end
	local function isPicked(): boolean
		local mine, picked = item(), props.selected()
		return mine ~= nil and picked ~= nil and mine.id == picked.id
	end
	local function isWorn(): boolean
		local mine = item()
		return mine ~= nil and props.worn()[mine.id] == true
	end
	local function isOwned(): boolean
		local mine = item()
		return mine ~= nil and props.owned()[mine.id] == true
	end
	local column, row = (index - 1) % COLUMNS, (index - 1) // COLUMNS
	return create("TextButton")({
		Name = "Item" .. index,
		Position = UDim2.fromOffset(16 + column * (TILE.X + TILE_GAP), GRID_TOP + row * (TILE.Y + TILE_GAP)),
		Size = UDim2.fromOffset(TILE.X, TILE.Y),
		BackgroundColor3 = function(): Color3
			return if isPicked() then Theme.wineLit else Theme.wineDeep
		end,
		AutoButtonColor = false,
		Text = "",
		Visible = function(): boolean
			return item() ~= nil
		end,
		Activated = function()
			local mine = item()
			if mine then
				props.onPick(mine)
			end
		end,
		create("UICorner")({ CornerRadius = UDim.new(0, 12) }),
		create("UIStroke")({
			Color = Theme.gold,
			Thickness = function(): number
				return if isPicked() then 2.5 else 1
			end,
			Transparency = function(): number
				return if isPicked() or isWorn() then 0 else 0.7
			end,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		create("ImageLabel")({
			Name = "Picture",
			Position = UDim2.fromOffset(25, 4),
			Size = UDim2.fromOffset(82, 82),
			BackgroundTransparency = 1,
			Image = function(): string
				local mine = item()
				return if mine then ("rbxthumb://type=Asset&id=%d&w=150&h=150"):format(mine.id) else ""
			end,
		}),
		create("TextLabel")({
			Name = "Title",
			Position = UDim2.fromOffset(8, 86),
			Size = UDim2.new(1, -16, 0, 26),
			BackgroundTransparency = 1,
			FontFace = Theme.sansLight,
			Text = function(): string
				local mine = item()
				return if mine then mine.name else ""
			end,
			TextSize = 11,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = Theme.cream,
			TextYAlignment = Enum.TextYAlignment.Top,
		}),
		create("TextLabel")({
			Name = "Tag",
			Position = UDim2.fromOffset(8, 114),
			Size = UDim2.new(1, -16, 0, 16),
			BackgroundTransparency = 1,
			FontFace = Theme.sans,
			Text = function(): string
				local mine = item()
				return if isWorn() then "WEARING" elseif isOwned() then "OWNED" elseif mine then priceOf(mine) else ""
			end,
			TextSize = 12,
			TextColor3 = function(): Color3
				return if isWorn() then Theme.good elseif isOwned() then Theme.muted else Theme.gold
			end,
		}),
	})
end

local function OutfitsScreen(props: Props): ScreenGui
	local scale = fit()
	local hidden, hiddenSpring = Ripple.useSpring(1, Theme.spring.slide)
	watch(props.open, function(open: boolean)
		hiddenSpring:setGoal(if open then 0 else 1)
	end)

	local function picked(): Item?
		return if props.open() then props.selected() else nil
	end
	local function pickedWorn(): boolean
		local item = picked()
		return item ~= nil and props.worn()[item.id] == true
	end
	local function pickedOwned(): boolean
		local item = picked()
		return item ~= nil and props.owned()[item.id] == true
	end
	local function anyWorn(): boolean
		return next(props.worn()) ~= nil
	end

	local shelves: { Instance } = {}
	local shelfWidth = (WIDTH - 32 - (#OutfitList.categories - 1) * 5) / #OutfitList.categories
	for i, category in ipairs(OutfitList.categories) do
		local function isOn(): boolean
			return props.shelf() == category.key
		end
		table.insert(
			shelves,
			Button({
				name = "Shelf_" .. category.key,
				position = UDim2.fromOffset(16 + (i - 1) * (shelfWidth + 5), 54),
				size = UDim2.fromOffset(shelfWidth, 42), -- tall enough for a thumb at the smallest scale
				text = category.text,
				textSize = 11,
				radius = 10,
				lip = 3,
				color = function(): Color3
					return if isOn() then Theme.gold else Theme.wineDeep
				end,
				textColor = function(): Color3
					return if isOn() then Theme.inkOnGold else Theme.cream
				end,
				enabled = props.open,
				onTap = function()
					props.onShelf(category.key)
				end,
			})
		)
	end

	local tiles: { Instance } = {}
	for i = 1, PER_PAGE do
		table.insert(tiles, Tile(props, i))
	end

	local gridBottom = GRID_TOP + ROWS * (TILE.Y + TILE_GAP)
	return create("ScreenGui")({
		Name = "ThreesOutfits",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5,

		create("Frame")({
			Name = "Fit",
			Size = function(): UDim2
				return UDim2.fromScale(1 / scale(), 1 / scale())
			end,
			BackgroundTransparency = 1,
			create("UIScale")({ Scale = scale }),

			create("Frame")({
				Name = "Panel",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = function(): UDim2
					return UDim2.new(1, -16 + (WIDTH + 40) * hidden(), 0.5, 0)
				end,
				Size = UDim2.fromOffset(WIDTH, HEIGHT),
				BackgroundColor3 = Theme.night,
				BackgroundTransparency = 0.04,
				Visible = function(): boolean
					return hidden() < 0.98
				end,
				create("UICorner")({ CornerRadius = UDim.new(0, 20) }),
				create("UIStroke")({ Color = Theme.gold, Thickness = 2 }),

				create("TextLabel")({
					Name = "Title",
					Position = UDim2.fromOffset(20, 14),
					Size = UDim2.fromOffset(300, 32),
					BackgroundTransparency = 1,
					FontFace = Theme.serif,
					Text = "OUTFITS",
					TextSize = 26,
					TextColor3 = Theme.gold,
					TextXAlignment = Enum.TextXAlignment.Left,
				}),
				create("TextBox")({
					Name = "Search",
					Position = UDim2.fromOffset(168, 11),
					Size = UDim2.fromOffset(WIDTH - 168 - 70, 36),
					BackgroundColor3 = Theme.wineDeep,
					FontFace = Theme.sansLight,
					PlaceholderText = "Search for anything to try on",
					PlaceholderColor3 = Theme.muted,
					Text = "",
					TextSize = 14,
					TextColor3 = Theme.cream,
					TextXAlignment = Enum.TextXAlignment.Left,
					ClearTextOnFocus = false,
					action(function(box: Instance)
						if box:IsA("TextBox") then
							box.FocusLost:Connect(function(entered: boolean)
								if entered then
									props.onSearch(box.Text)
								end
							end)
						end
					end),
					create("UICorner")({ CornerRadius = UDim.new(0, 10) }),
					create("UIStroke")({
						Color = Theme.gold,
						Thickness = 1,
						Transparency = 0.5,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
					create("UIPadding")({ PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
				}),
				Button({
					name = "Close",
					anchorPoint = Vector2.new(1, 0),
					position = UDim2.new(1, -12, 0, 8),
					size = UDim2.fromOffset(46, 42),
					text = "X",
					textSize = 16,
					radius = 12,
					lip = 3,
					color = function(): Color3
						return Theme.wineDeep
					end,
					textColor = function(): Color3
						return Theme.cream
					end,
					enabled = props.open,
					onTap = props.onClose,
				}),
				shelves,
				tiles,
				create("TextLabel")({
					Name = "Status",
					Position = UDim2.fromOffset(16, GRID_TOP),
					Size = UDim2.new(1, -32, 0, ROWS * (TILE.Y + TILE_GAP)),
					BackgroundTransparency = 1,
					FontFace = Theme.sansLight,
					Text = function(): string
						return if props.loading()
							then "Fetching the shelf."
							else "Nothing was found. Try another shelf."
					end,
					TextSize = 15,
					TextColor3 = Theme.muted,
					Visible = function(): boolean
						return #props.items() == 0
					end,
				}),

				Button({
					name = "Previous",
					position = UDim2.fromOffset(16, gridBottom + 2),
					size = UDim2.fromOffset(104, 40),
					text = "BACK",
					textSize = 13,
					radius = 10,
					lip = 3,
					color = function(): Color3
						return Theme.wineDeep
					end,
					textColor = function(): Color3
						return Theme.cream
					end,
					enabled = function(): boolean
						return props.open() and props.page() > 1 and not props.loading()
					end,
					onTap = function()
						props.onPage(-1)
					end,
				}),
				Button({
					name = "Next",
					anchorPoint = Vector2.new(1, 0),
					position = UDim2.new(1, -16, 0, gridBottom + 2),
					size = UDim2.fromOffset(104, 40),
					text = "MORE",
					textSize = 13,
					radius = 10,
					lip = 3,
					color = function(): Color3
						return Theme.wineDeep
					end,
					textColor = function(): Color3
						return Theme.cream
					end,
					enabled = function(): boolean
						return props.open() and props.hasNext() and not props.loading()
					end,
					onTap = function()
						props.onPage(1)
					end,
				}),

				create("TextLabel")({
					Name = "Picked",
					Position = UDim2.fromOffset(128, gridBottom + 2),
					Size = UDim2.fromOffset(WIDTH - 256, 40),
					BackgroundTransparency = 1,
					FontFace = Theme.sans,
					Text = function(): string
						local item = picked()
						return if item then item.name else "Pick something to try on."
					end,
					TextSize = 13,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextColor3 = Theme.cream,
				}),
				Button({
					name = "Try",
					position = UDim2.fromOffset(16, HEIGHT - 58),
					size = UDim2.fromOffset(176, 44),
					text = function(): string
						return if pickedWorn() then "TAKE OFF" else "TRY ON"
					end,
					textSize = 16,
					color = function(): Color3
						return Theme.wineDeep
					end,
					textColor = function(): Color3
						return Theme.cream
					end,
					outline = function(): Color3?
						return Theme.gold
					end,
					enabled = function(): boolean
						return picked() ~= nil
					end,
					onTap = props.onTry,
				}),
				Button({
					name = "Buy",
					position = UDim2.fromOffset(200, HEIGHT - 58),
					size = UDim2.fromOffset(196, 44),
					text = function(): string
						local item = picked()
						return if not item
							then "BUY"
							elseif pickedOwned() then "OWNED"
							elseif item.price <= 0 then "GET · FREE"
							else "BUY · " .. priceOf(item)
					end,
					textSize = 16,
					color = function(): Color3
						return Theme.gold
					end,
					textColor = function(): Color3
						return Theme.inkOnGold
					end,
					enabled = function(): boolean
						return picked() ~= nil and not pickedOwned()
					end,
					onTap = props.onBuy,
				}),
				Button({
					name = "Reset",
					anchorPoint = Vector2.new(1, 0),
					position = UDim2.new(1, -16, 0, HEIGHT - 58),
					size = UDim2.fromOffset(172, 44),
					text = "TAKE ALL OFF",
					textSize = 14,
					color = function(): Color3
						return Theme.wineDeep
					end,
					textColor = function(): Color3
						return Theme.cream
					end,
					enabled = function(): boolean
						return props.open() and anyWorn()
					end,
					onTap = props.onReset,
				}),
			}),
		}),
	}) :: ScreenGui
end

return OutfitsScreen
