--!strict
--[[
	Pictures — the painted layers an animal wears: eyes, mouths, ear linings, fur
	patterns and what is printed on a top.

	Each was drawn by art/character_textures.py to fill one face of one kit piece's
	box, and uploaded to Tripp's account (sources in Threes-Models/kit/characters).
	All but the eyes are white on clear, to be tinted.
]]

local function asset(id: number): string
	return "rbxassetid://" .. id
end

local Pictures = {
	-- the front of the head
	eyes = {
		round = asset(82855677620313),
		dot = asset(91700473999182),
		happy = asset(135584330892086),
	},
	mouth = {
		smile = asset(93201669499596),
		flat = asset(100503024088777),
		tongue = asset(101761452036951),
	},
	blush = asset(139005678143386),
	pattern = {
		tabby = asset(89663085190769),
		mask = asset(86049806578258),
		patch = asset(112690319812496),
	},
	-- the back of the head (a pattern with nothing there has no entry)
	patternBack = {
		tabby = asset(133897862321314),
		patch = asset(92865952818703),
	},
	-- the front of each pair of ears
	ears = {
		cat = asset(88543876534439),
		fox = asset(100528019623258),
		bunny = asset(91465805990671),
		bear = asset(124096032655282),
	},
	-- the front of the torso
	belly = asset(110756390733434),
	print = {
		bib = asset(79172304418420),
		buttons = asset(94211529213687),
	},
	neck = {
		scarf = asset(130973584756706),
		bowtie = asset(136685648102020),
	},
}

return Pictures
