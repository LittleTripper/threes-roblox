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

local rgb = Color3.fromRGB

-- The kinds of item. You wear at most one of each.
Catalog.CHARACTER = "character" -- the animal you are, walking about and at the table
Catalog.AURA = "aura" -- a glow that follows you
Catalog.HAT = "hat"
Catalog.WIN = "win" -- what bursts over the table when you win a game
Catalog.KINDS = { Catalog.CHARACTER, Catalog.AURA, Catalog.HAT, Catalog.WIN }

Catalog.PAY_FOR_PLAYING = 20 -- chips for finishing a game
Catalog.PAY_FOR_WINNING = 30 -- and this many more for winning it
Catalog.STARTING_CHIPS = 100

Catalog.ITEMS = {
	-- characters: who you are, everywhere (their looks are in Animal/Presets). The free
	-- ones are where everybody starts.
	{ id = "mittens", kind = "character", name = "Mittens", price = 0, bot = 1 },
	{ id = "rusty", kind = "character", name = "Rusty", price = 0, bot = 2 },
	{ id = "clover", kind = "character", name = "Clover", price = 450, bot = 3 },
	{ id = "bruno", kind = "character", name = "Bruno", price = 450, bot = 4 },
	-- more characters: a house animal's shape in its own colours
	{
		id = "snowball",
		kind = "character",
		name = "Snowball",
		price = 600,
		bot = 1,
		tint = {
			fur = rgb(244, 242, 236),
			clothes = rgb(40, 56, 96),
			bow = rgb(190, 50, 60),
			ears = rgb(244, 190, 200),
		},
	},
	{
		id = "shadow",
		kind = "character",
		name = "Shadow",
		price = 700,
		bot = 2,
		tint = { fur = rgb(52, 50, 62), clothes = rgb(132, 30, 42), bow = rgb(226, 184, 84), ears = rgb(110, 90, 120) },
	},
	{
		id = "honey",
		kind = "character",
		name = "Honey",
		price = 700,
		bot = 3,
		tint = { fur = rgb(232, 186, 104), clothes = rgb(40, 110, 110), ears = rgb(250, 220, 170) },
	},
	{
		id = "bao",
		kind = "character",
		name = "Bao",
		price = 800,
		bot = 4,
		tint = { fur = rgb(240, 238, 232), clothes = rgb(34, 32, 38), bow = rgb(80, 150, 90), ears = rgb(34, 32, 38) },
	},
	{
		id = "mint",
		kind = "character",
		name = "Mint",
		price = 900,
		bot = 3,
		tint = { fur = rgb(160, 220, 190), clothes = rgb(244, 236, 214), ears = rgb(240, 250, 240) },
	},
	{
		id = "duke",
		kind = "character",
		name = "Duke",
		price = 1200,
		bot = 4,
		tint = {
			fur = rgb(226, 184, 84),
			clothes = rgb(84, 40, 110),
			bow = rgb(244, 236, 214),
			accent = rgb(226, 184, 84),
		},
	},
	-- auras (drawn by Looks)
	{ id = "ember", kind = "aura", name = "Ember", price = 150 },
	{ id = "frost", kind = "aura", name = "Frost", price = 150 },
	{ id = "lucky", kind = "aura", name = "Lucky", price = 220 },
	{ id = "midnight", kind = "aura", name = "Midnight", price = 280 },
	{ id = "royal", kind = "aura", name = "Royal", price = 400 },
	{ id = "fullhouse", kind = "aura", name = "Full House", price = 650 },
	{ id = "highroller", kind = "aura", name = "High Roller", price = 900 },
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

-- Chips for coming back: day 1 to day 7 of a streak, then round again. Miss a day and
-- the streak starts over at day 1.
Catalog.DAILY_CHIPS = { 20, 30, 40, 50, 60, 80, 150 }
Catalog.DAY_SECONDS = 86400 -- a "day" is a UTC day, the same for every player

-- Which day it is, given the time in seconds since 1970.
function Catalog.dayOf(seconds: number): number
	return math.floor(seconds / Catalog.DAY_SECONDS)
end

-- What claiming on `today` would do to this record: the streak day it would be (1 to 7)
-- and the chips it pays; or nil if today has been claimed already.
function Catalog.dailyOffer(record: Types.DailyRecord, today: number): (number?, number?)
	if record.day >= today then
		return nil, nil
	end
	local streak = if record.day == today - 1 then record.streak % #Catalog.DAILY_CHIPS + 1 else 1
	return streak, Catalog.DAILY_CHIPS[streak]
end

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
