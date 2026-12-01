--!strict
--[[
	Shelf — what the Roblox catalogue has for one category of the outfit shop.

		local items = Shelf.load("hats", 17)          -- yields; at least 17 items if there are that many
		local found = Shelf.load("search:top hat", 9) -- the same for something typed in

	The catalogue is asked a page at a time and everything it has answered is kept for
	the visit, so walking back and forth along a shelf never asks twice.
]]

local AvatarEditorService = game:GetService("AvatarEditorService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OutfitList = require(ReplicatedStorage:WaitForChild("Threes"):WaitForChild("OutfitList"))

export type Item = { id: number, name: string, price: number, creator: string }

type Stock = {
	items: { Item },
	pages: CatalogPages?, -- nil once the catalogue has no more
	read: number, -- catalogue pages read so far
}

local Shelf = {}

local stocks: { [string]: Stock } = {}

local SEARCH = "search:" -- a key that starts with this is a search for the words after it

-- Every kind of item the shop carries, for a search across all the shelves.
local function everything(): { Enum.AvatarAssetType }
	local all: { Enum.AvatarAssetType } = {}
	for _, category in ipairs(OutfitList.categories) do
		for _, assetType in ipairs(category.assetTypes) do
			table.insert(all, assetType)
		end
	end
	return all
end

-- What to ask the catalogue for a key: a shelf's kinds, most favourited first, or a
-- search's words across every kind, best match first.
local function paramsFor(key: string): CatalogSearchParams?
	local params = CatalogSearchParams.new()
	params.MaxPrice = OutfitList.DEAREST
	if string.sub(key, 1, #SEARCH) == SEARCH then
		params.SearchKeyword = string.sub(key, #SEARCH + 1)
		params.AssetTypes = everything()
		params.SortType = Enum.CatalogSortType.Relevance
		return params
	end
	for _, category in ipairs(OutfitList.categories) do
		if category.key == key then
			params.AssetTypes = category.assetTypes
			params.SortType = Enum.CatalogSortType.MostFavorited
			return params
		end
	end
	return nil
end

-- The key for a search for these words.
function Shelf.searchKey(words: string): string
	return SEARCH .. words
end

-- One catalogue answer, tidied: only single items with a known price.
local function take(stock: Stock, page: { any })
	for _, found in ipairs(page) do
		local id, name, price = found.Id, found.Name, found.Price
		if
			found.ItemType == "Asset"
			and typeof(id) == "number"
			and typeof(name) == "string"
			and typeof(price) == "number"
		then
			local creator = if typeof(found.CreatorName) == "string" then found.CreatorName else ""
			table.insert(stock.items, { id = id, name = name, price = price, creator = creator })
		end
	end
end

local function open(params: CatalogSearchParams): Stock
	local stock: Stock = { items = {}, pages = nil, read = 0 }
	local ok, pages = pcall(function()
		return AvatarEditorService:SearchCatalog(params)
	end)
	if ok then
		stock.pages = pages
		stock.read = 1
		take(stock, pages:GetCurrentPage())
		if pages.IsFinished then
			stock.pages = nil
		end
	end
	return stock
end

local PICKED_EACH = 6 -- items taken from each search of a picked shelf

local function categoryOf(key: string): OutfitList.Category?
	for _, category in ipairs(OutfitList.categories) do
		if category.key == key then
			return category
		end
	end
	return nil
end

-- A picked shelf: the best matches of each of its searches, one from each in turn, with
-- nothing twice. Yields while the catalogue answers.
local function picked(searches: { string }): { Item }
	local lists: { { Item } } = {}
	for _, words in ipairs(searches) do
		table.insert(lists, Shelf.load(Shelf.searchKey(words), PICKED_EACH))
	end
	local items: { Item }, seen: { [number]: boolean } = {}, {}
	for turn = 1, PICKED_EACH do
		for _, list in ipairs(lists) do
			local item = list[turn]
			if item and not seen[item.id] then
				seen[item.id] = true
				table.insert(items, item)
			end
		end
	end
	return items
end

-- Everything on a shelf once at least `count` items are known (or the catalogue has no
-- more). Yields while the catalogue answers. An empty list means it could not be reached.
function Shelf.load(key: string, count: number): { Item }
	local category = categoryOf(key)
	if category and category.searches then
		return picked(category.searches)
	end
	local kept = stocks[key]
	local params = if kept then nil else paramsFor(key)
	if not kept and not params then
		return {}
	end
	local stock: Stock = kept or open(params :: CatalogSearchParams)
	if not kept and stock.read > 0 then
		stocks[key] = stock -- a failed first ask is not kept, so it is tried again
	end
	while #stock.items < count do
		local pages = stock.pages
		if not pages then
			break
		end
		local ok = pcall(function()
			pages:AdvanceToNextPageAsync()
		end)
		if not ok then
			break
		end
		stock.read += 1
		take(stock, pages:GetCurrentPage())
		if pages.IsFinished then
			stock.pages = nil
		end
	end
	return stock.items
end

-- Whether a shelf might have more than is known so far.
function Shelf.hasMore(key: string): boolean
	local stock = stocks[key]
	return stock ~= nil and stock.pages ~= nil
end

return Shelf
