--!strict
--[[
	Presets — what each character the wardrobe sells looks like, by item id.

	A look is a species and a set of layers (see Types.AnimalLook). These ten are the
	house animals and the characters built from them; a player's own mix-and-match look
	will be the same shape.
]]

local Types = require(script.Parent.Parent.Types)

type Look = Types.AnimalLook

local rgb = Color3.fromRGB

local INK = rgb(38, 30, 34)
local CREAM = rgb(246, 240, 226)
local PINK = rgb(240, 170, 180)

local Presets = {}

Presets.DEFAULT = "mittens" -- who you are before you have chosen

Presets.LOOKS = {
	mittens = {
		species = "cat",
		fur = rgb(126, 134, 156),
		ears = PINK,
		pattern = "tabby",
		patternColor = rgb(84, 90, 112),
		eyes = "round",
		mouth = "smile",
		blush = true,
		top = CREAM,
		sleeves = true,
		neck = "bowtie",
		neckColor = rgb(52, 92, 170),
	},
	rusty = {
		species = "fox",
		fur = rgb(226, 122, 56),
		ears = rgb(74, 46, 40),
		pattern = "mask",
		patternColor = CREAM,
		eyes = "round",
		mouth = "smile",
		top = rgb(44, 58, 92),
		sleeves = true,
		neck = "scarf",
		neckColor = rgb(196, 52, 48),
	},
	clover = {
		species = "bunny",
		fur = rgb(246, 240, 232),
		ears = PINK,
		eyes = "dot",
		mouth = "flat",
		blush = true,
		top = rgb(196, 176, 214),
		sleeves = true,
		print = "buttons",
		printColor = CREAM,
	},
	bruno = {
		species = "bear",
		fur = rgb(196, 128, 66),
		ears = rgb(236, 190, 140),
		pattern = "mask",
		patternColor = rgb(236, 200, 150),
		eyes = "round",
		mouth = "smile",
		blush = true,
		top = rgb(54, 124, 78),
		sleeves = true,
		neck = "bowtie",
		neckColor = rgb(200, 50, 50),
	},
	snowball = {
		species = "cat",
		fur = rgb(244, 242, 236),
		ears = rgb(244, 190, 200),
		eyes = "round",
		mouth = "smile",
		blush = true,
		top = rgb(40, 56, 96),
		sleeves = true,
		neck = "scarf",
		neckColor = rgb(190, 50, 60),
	},
	shadow = {
		species = "fox",
		fur = rgb(58, 56, 70),
		ears = rgb(110, 90, 120),
		pattern = "mask",
		patternColor = rgb(96, 92, 112),
		eyes = "happy",
		mouth = "smile",
		top = rgb(132, 30, 42),
		sleeves = true,
		neck = "bowtie",
		neckColor = rgb(226, 184, 84),
	},
	honey = {
		species = "bunny",
		fur = rgb(232, 186, 104),
		ears = rgb(250, 220, 170),
		pattern = "patch",
		patternColor = CREAM,
		eyes = "round",
		mouth = "tongue",
		blush = true,
		bottoms = rgb(40, 110, 110),
		print = "bib",
		printColor = rgb(40, 110, 110),
		belly = CREAM,
	},
	bao = {
		species = "bear",
		fur = rgb(240, 238, 232),
		ears = rgb(34, 32, 38),
		pattern = "patch",
		patternColor = rgb(34, 32, 38),
		eyes = "dot",
		mouth = "smile",
		blush = true,
		top = rgb(34, 32, 38),
		sleeves = true,
		neck = "scarf",
		neckColor = rgb(80, 150, 90),
	},
	mint = {
		species = "bunny",
		fur = rgb(160, 220, 190),
		ears = rgb(240, 250, 240),
		eyes = "happy",
		mouth = "smile",
		blush = true,
		top = rgb(244, 236, 214),
		print = "buttons",
		printColor = rgb(160, 220, 190),
	},
	duke = {
		species = "bear",
		fur = rgb(226, 184, 84),
		ears = rgb(250, 226, 150),
		pattern = "tabby",
		patternColor = rgb(184, 132, 50),
		eyes = "round",
		mouth = "smile",
		top = rgb(84, 40, 110),
		sleeves = true,
		neck = "bowtie",
		neckColor = rgb(244, 236, 214),
	},
} :: { [string]: Look }

Presets.INK = INK

-- The look of the character with this item id; the default animal for nil or an unknown id.
function Presets.of(id: string?): Look
	return (id and Presets.LOOKS[id]) or Presets.LOOKS[Presets.DEFAULT]
end

return Presets
