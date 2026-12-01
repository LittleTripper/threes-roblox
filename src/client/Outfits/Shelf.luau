--!strict
--[[
	Shelf — what the Roblox catalogue has for one category of the outfit shop.

		local items = Shelf.load("hats", 2)   -- yields; everything found up to page 2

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

local function categoryOf(key: string): OutfitList.Category?
	for _, category in ipairs(OutfitList.categories) do
		if category.key == key then
			return category
		end
	end
	return nil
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

local function open(category: OutfitList.Category): Stock
	local stock: Stock = { items = {}, pages = nil, read = 0 }
	local params = CatalogSearchParams.new()
	params.AssetTypes = category.assetTypes
	params.SortType = Enum.CatalogSortType.MostFavorited
	params.MaxPrice = OutfitList.DEAREST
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

-- Everything on a shelf once at least `count` items are known (or the catalogue has no
-- more). Yields while the catalogue answers. An empty list means it could not be reached.
function Shelf.load(key: string, count: number): { Item }
	local category = categoryOf(key)
	if not category then
		return {}
	end
	local kept = stocks[key]
	local stock: Stock = kept or open(category)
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
