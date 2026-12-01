--!strict
--[[
	OutfitList — what the outfit shop sells, and what the server will let anyone wear.

	The outfit shop shows real items from the Roblox catalogue. A player can try one on
	(for this visit, on their own avatar) and buy it without leaving the game; Roblox
	pays the experience a share of every catalogue item sold inside it.

	Each category is one shelf: the kinds of catalogue item on it, and how such an item
	is worn. The first shelf, CLUB, is picked by hand: a list of searches that suit a card
	room. Only items of a kind listed here can be tried on, whatever a client asks.
]]

export type Category = {
	key: string,
	text: string, -- on its tab
	assetTypes: { Enum.AvatarAssetType },
	-- A picked shelf: instead of everything of its kinds, the best matches for each of
	-- these searches, dealt out in turn. Change the words to change what is featured.
	searches: { string }?,
}

-- How an item of a catalogue kind goes on an avatar: as an accessory of some type, or
-- as the classic shirt or trousers.
export type Wear = { accessory: Enum.AccessoryType?, classic: ("Shirt" | "Pants")? }

local OutfitList = {}

OutfitList.MOST_AT_ONCE = 8 -- tried-on items a player can wear together
OutfitList.DEAREST = 400 -- Robux: dearer items are not shown, to keep the shelves friendly

OutfitList.categories = {
	-- the first shelf, and the one the shop opens on: dressing for a card room
	{
		key = "club",
		text = "CLUB",
		assetTypes = {},
		searches = { "top hat", "bow tie", "monocle", "fedora", "suit jacket", "tuxedo" },
	},
	{ key = "hats", text = "HATS", assetTypes = { Enum.AvatarAssetType.Hat } },
	{ key = "hair", text = "HAIR", assetTypes = { Enum.AvatarAssetType.HairAccessory } },
	{ key = "face", text = "FACE", assetTypes = { Enum.AvatarAssetType.FaceAccessory } },
	{
		key = "neck",
		text = "NECK",
		assetTypes = { Enum.AvatarAssetType.NeckAccessory, Enum.AvatarAssetType.ShoulderAccessory },
	},
	{
		key = "back",
		text = "BACK",
		assetTypes = { Enum.AvatarAssetType.BackAccessory, Enum.AvatarAssetType.WaistAccessory },
	},
	{ key = "shirts", text = "SHIRTS", assetTypes = { Enum.AvatarAssetType.Shirt } },
	{ key = "pants", text = "PANTS", assetTypes = { Enum.AvatarAssetType.Pants } },
} :: { Category }

-- By the catalogue's numeric asset type (what MarketplaceService reports for an item).
local WEAR: { [number]: Wear } = {
	[Enum.AssetType.Hat.Value] = { accessory = Enum.AccessoryType.Hat },
	[Enum.AssetType.HairAccessory.Value] = { accessory = Enum.AccessoryType.Hair },
	[Enum.AssetType.FaceAccessory.Value] = { accessory = Enum.AccessoryType.Face },
	[Enum.AssetType.NeckAccessory.Value] = { accessory = Enum.AccessoryType.Neck },
	[Enum.AssetType.ShoulderAccessory.Value] = { accessory = Enum.AccessoryType.Shoulder },
	[Enum.AssetType.FrontAccessory.Value] = { accessory = Enum.AccessoryType.Front },
	[Enum.AssetType.BackAccessory.Value] = { accessory = Enum.AccessoryType.Back },
	[Enum.AssetType.WaistAccessory.Value] = { accessory = Enum.AccessoryType.Waist },
	[Enum.AssetType.Shirt.Value] = { classic = "Shirt" },
	[Enum.AssetType.Pants.Value] = { classic = "Pants" },
}

-- How an item of this catalogue asset type is worn, or nil if the shop does not carry it.
function OutfitList.wearOf(assetTypeId: number): Wear?
	return WEAR[assetTypeId]
end

return OutfitList
