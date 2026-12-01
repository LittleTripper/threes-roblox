--!strict
--[[
	Perks — what money can do at the card table, in one place.

	Two things, both kept small enough that the cards still decide who wins:

		VIP    a game pass. Double chips from every game. Nothing at the table changes.
		PEEK   once a game, for chips, look at one of your own face-down cards.

	Any seated player can switch perks off for a table before the deal (PERKS OFF), so
	friends who want a plain game can have one. Tables start with perks on.

	Prices and the pass id are here so they can be changed without touching the code
	that uses them.
]]

local Perks = {}

Perks.VIP_PASS_ID = 0 -- the game pass's id on Roblox; 0 means it is not on sale yet
Perks.VIP_PAY_MULTIPLIER = 2 -- chips from playing and winning are multiplied by this

Perks.PEEK_PRICE = 40 -- chips
Perks.PEEKS_PER_GAME = 1
Perks.PEEK_SECONDS = 3.5 -- how long the card is shown to you

return Perks
