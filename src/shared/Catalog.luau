--!strict
--[[
	Catalog — everything the wardrobe sells, and what playing pays.

	Everything here is cosmetic. Nothing changes the cards you are dealt or what
	you may play. Prices are in chips; chips come from playing, or from Robux.
]]

local Types = require(script.Parent.Types)

type Item = Types.Item
type ChipPack = Types.ChipPack

local Catalog = {}

-- The kinds of item. You wear at most one of each.
Catalog.CHARACTER = "character" -- who sits in your chair at the table
Catalog.AURA = "aura" -- a glow that follows you
Catalog.HAT = "hat"
Catalog.WIN = "win" -- what bursts over the table when you win a game
Catalog.KINDS = { Catalog.CHARACTER, Catalog.AURA, Catalog.HAT, Catalog.WIN }

Catalog.PAY_FOR_PLAYING = 20 -- chips for finishing a game
Catalog.PAY_FOR_WINNING = 30 -- and this many more for winning it
Catalog.STARTING_CHIPS = 100

Catalog.ITEMS = {
	-- characters: `bot` is the animal's seat number in the table template
	{ id = "mittens", kind = "character", name = "Mittens", price = 300, bot = 1 },
	{ id = "rusty", kind = "character", name = "Rusty", price = 300, bot = 2 },
	{ id = "clover", kind = "character", name = "Clover", price = 450, bot = 3 },
	{ id = "bruno", kind = "character", name = "Bruno", price = 450, bot = 4 },
	-- auras (drawn by Looks)
	{ id = "ember", kind = "aura", name = "Ember", price = 150 },
	{ id = "frost", kind = "aura", name = "Frost", price = 150 },
	{ id = "lucky", kind = "aura", name = "Lucky", price = 220 },
	{ id = "midnight", kind = "aura", name = "Midnight", price = 280 },
	{ id = "royal", kind = "aura", name = "Royal", price = 400 },
	-- hats (built by Looks)
	{ id = "party", kind = "hat", name = "Party Hat", price = 80 },
	{ id = "tophat", kind = "hat", name = "Top Hat", price = 160 },
	{ id = "dealer", kind = "hat", name = "Dealer's Visor", price = 120 },
	{ id = "crown", kind = "hat", name = "Crown", price = 350 },
	-- win moments (drawn by Looks)
	{ id = "confetti", kind = "win", name = "Confetti", price = 200 },
	{ id = "fireworks", kind = "win", name = "Fireworks", price = 350 },
	{ id = "goldrain", kind = "win", name = "Gold Rain", price = 500 },
} :: { Item }

Catalog.CHIP_PACKS = {
	{ product = 3737762016, chips = 500, name = "Handful", robux = 49 },
	{ product = 3737762056, chips = 1500, name = "Stack", robux = 129 },
	{ product = 3737762065, chips = 5000, name = "Tower", robux = 399 },
} :: { ChipPack }

local byId: { [string]: Item } = {}
for _, item in ipairs(Catalog.ITEMS) do
	assert(byId[item.id] == nil, "two catalog items share the id " .. item.id)
	byId[item.id] = item
end

function Catalog.item(id: string): Item?
	return byId[id]
end

function Catalog.ofKind(kind: Types.ItemKind): { Item }
	local list: { Item } = {}
	for _, item in ipairs(Catalog.ITEMS) do
		if item.kind == kind then
			table.insert(list, item)
		end
	end
	return list
end

function Catalog.pack(product: number): ChipPack?
	for _, pack in ipairs(Catalog.CHIP_PACKS) do
		if pack.product == product then
			return pack
		end
	end
	return nil
end

return Catalog
