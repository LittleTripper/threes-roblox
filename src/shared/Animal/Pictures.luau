--!strict
--[[
	Pictures — the painted layers an animal wears: eyes, mouths, blush, fur markings and
	what is printed on the front of a body.

	Each was drawn by art/character_textures.py to fill one face of one painted kit
	piece's box (the head's front or back, the torso's front), and uploaded to Tripp's
	account (sources in Threes-Models/kit/characters/v4/textures). All but the eyes are
	white on clear, to be tinted. Ears' linings, scarves and bow ties are pieces of the
	kit, not pictures.
]]

local function asset(id: number): string
	return "rbxassetid://" .. id
end

local Pictures = {
	-- the front of the head
	eyes = {
		round = asset(81034686685237),
		dot = asset(111836772457940),
		happy = asset(90283824574455),
	},
	mouth = {
		smile = asset(74790797092363),
		flat = asset(128084306450460),
		tongue = asset(81907273366658),
	},
	blush = asset(93350137967271),
	pattern = {
		tabby = asset(80740992077741),
		mask = asset(135817714766076),
		patch = asset(72877149198450),
	},
	-- the back of the head (a pattern with nothing there has no entry)
	patternBack = {
		tabby = asset(134639933432557),
		patch = asset(72279425393852),
	},
	-- the front of the torso
	belly = asset(113696515206835),
	print = {
		bib = asset(126095898963661),
		buttons = asset(93120167506662),
	},
}

return Pictures
