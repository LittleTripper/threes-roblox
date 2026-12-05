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
-- Layers: each changes one thing about the animal you chose. Take one off and that part
-- goes back to the character's own.
Catalog.FUR = "fur"
Catalog.PATTERN = "pattern" -- markings on the head
Catalog.EYES = "eyes"
Catalog.MOUTH = "mouth"
Catalog.TOP = "top"
Catalog.NECK = "neck" -- a scarf or a bow tie
Catalog.LAYERS = { Catalog.FUR, Catalog.PATTERN, Catalog.EYES, Catalog.MOUTH, Catalog.TOP, Catalog.NECK }
Catalog.KINDS = {
	Catalog.CHARACTER,
	Catalog.FUR,
	Catalog.PATTERN,
	Catalog.EYES,
	Catalog.MOUTH,
	Catalog.TOP,
	Catalog.NECK,
	Catalog.AURA,
	Catalog.HAT,
	Catalog.WIN,
}

Catalog.PAY_FOR_PLAYING = 20 -- chips for finishing a game
Catalog.PAY_FOR_WINNING = 30 -- and this many more for winning it
Catalog.STARTING_CHIPS = 100

Catalog.ITEMS = {
	-- layers (see Catalog.LAYERS). Free ones are there for everybody from the start.
	{ id = "fur_cream", kind = "fur", name = "Cream", price = 0, color = rgb(246, 236, 214) },
	{ id = "fur_grey", kind = "fur", name = "Grey", price = 0, color = rgb(126, 134, 156) },
	{ id = "fur_ginger", kind = "fur", name = "Ginger", price = 0, color = rgb(226, 122, 56) },
	{ id = "fur_brown", kind = "fur", name = "Brown", price = 60, color = rgb(150, 98, 60) },
	{ id = "fur_white", kind = "fur", name = "Snow", price = 60, color = rgb(250, 250, 250) },
	{ id = "fur_black", kind = "fur", name = "Midnight", price = 120, color = rgb(48, 46, 56) },
	{ id = "fur_gold", kind = "fur", name = "Gold", price = 200, color = rgb(232, 186, 84) },
	{ id = "fur_mint", kind = "fur", name = "Mint", price = 350, color = rgb(160, 220, 190) },
	{ id = "fur_rose", kind = "fur", name = "Rose", price = 350, color = rgb(244, 170, 190) },
	{ id = "fur_sky", kind = "fur", name = "Sky", price = 350, color = rgb(150, 196, 240) },
	{ id = "pattern_tabby", kind = "pattern", name = "Tabby", price = 80, picture = "tabby" },
	{ id = "pattern_mask", kind = "pattern", name = "Mask", price = 80, picture = "mask" },
	{ id = "pattern_patch", kind = "pattern", name = "Patch", price = 120, picture = "patch" },
	{ id = "eyes_round", kind = "eyes", name = "Bright", price = 0, picture = "round" },
	{ id = "eyes_dot", kind = "eyes", name = "Button", price = 40, picture = "dot" },
	{ id = "eyes_happy", kind = "eyes", name = "Smiling", price = 80, picture = "happy" },
	{ id = "mouth_smile", kind = "mouth", name = "Smile", price = 0, picture = "smile" },
	{ id = "mouth_flat", kind = "mouth", name = "Calm", price = 40, picture = "flat" },
	{ id = "mouth_tongue", kind = "mouth", name = "Cheeky", price = 80, picture = "tongue" },
	{ id = "top_none", kind = "top", name = "Bare fur", price = 0, picture = "none" },
	{ id = "top_cream", kind = "top", name = "Cream", price = 40, color = rgb(246, 240, 226) },
	{ id = "top_navy", kind = "top", name = "Navy", price = 40, color = rgb(44, 58, 92) },
	{ id = "top_green", kind = "top", name = "Green", price = 40, color = rgb(54, 124, 78) },
	{ id = "top_red", kind = "top", name = "Red", price = 60, color = rgb(190, 50, 56) },
	{ id = "top_purple", kind = "top", name = "Purple", price = 80, color = rgb(104, 60, 140) },
	{ id = "top_black", kind = "top", name = "Black", price = 120, color = rgb(34, 32, 38) },
	{ id = "top_gold", kind = "top", name = "Gold", price = 200, color = rgb(226, 184, 84) },
	{
		id = "neck_scarf_red",
		kind = "neck",
		name = "Red scarf",
		price = 60,
		picture = "scarf",
		color = rgb(196, 52, 48),
	},
	{
		id = "neck_scarf_green",
		kind = "neck",
		name = "Green scarf",
		price = 60,
		picture = "scarf",
		color = rgb(80, 150, 90),
	},
	{
		id = "neck_bow_blue",
		kind = "neck",
		name = "Blue bow",
		price = 60,
		picture = "bowtie",
		color = rgb(52, 92, 170),
	},
	{ id = "neck_bow_red", kind = "neck", name = "Red bow", price = 60, picture = "bowtie", color = rgb(200, 50, 50) },
	{
		id = "neck_bow_gold",
		kind = "neck",
		name = "Gold bow",
		price = 150,
		picture = "bowtie",
		color = rgb(226, 184, 84),
	},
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
