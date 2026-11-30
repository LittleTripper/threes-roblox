--!strict
--[[
	AuraList — every aura the game has, as data.

	An aura is a few quiet layers, each one particle emitter (Auras builds them).
	Where a layer is born:
		body   anywhere in a box round the player
		feet   on a disc at floor level
		floor  flat on the floor, one at a time, growing as it fades (a pulse of light)
		crown  flat over the head (a halo)

	To add an aura: add an entry here, and an item with the same id to Catalog.
]]

local Common = require(script.Parent.Common)

export type Place = "body" | "feet" | "floor" | "crown"

export type Layer = {
	place: Place,
	texture: string,
	from: Color3,
	to: Color3?, -- fades to this; the same colour throughout if left out
	size: number, -- studs across at its largest
	rate: number, -- born per second
	life: number, -- seconds
	rise: number?, -- studs per second straight up (negative falls)
	drift: number?, -- sideways wander, studs per second
	glow: number?, -- 0 dull .. 1 burns bright
	spin: number?, -- degrees per second, either way
	sheet: boolean?, -- the texture is a 2 x 2 sheet: each particle shows one picture from it
	faint: number?, -- 0 solid .. 1 unseen at its clearest (default 0.1)
}

export type Aura = { light: Color3, brightness: number, layers: { Layer } }

local GOLD = Color3.fromRGB(232, 196, 110)
local CREAM = Color3.fromRGB(244, 234, 210)
local WINE = Color3.fromRGB(190, 60, 70)

local AuraList: { [string]: Aura } = {
	-- a hearth: embers lifting off you, a low flame, firelight on the floor
	ember = {
		light = Color3.fromRGB(255, 170, 90),
		brightness = 0.9,
		layers = {
			{
				place = "body",
				texture = Common.MOTE,
				from = Color3.fromRGB(255, 200, 120),
				to = Color3.fromRGB(230, 80, 30),
				size = 0.77,
				rate = 22.4,
				life = 2.4,
				rise = 1.5,
				drift = 0.5,
				glow = 1,
			},
			{
				place = "feet",
				texture = Common.FLAME,
				from = Color3.fromRGB(255, 190, 110),
				to = Color3.fromRGB(200, 60, 30),
				size = 1.3,
				rate = 13.5,
				life = 1,
				rise = 1.6,
				drift = 0.2,
				glow = 0.9,
				faint = 0.2,
			},
			{
				place = "floor",
				texture = Common.RING,
				from = Color3.fromRGB(255, 160, 80),
				size = 5.4,
				rate = 0.8,
				life = 2.6,
				glow = 1,
				faint = 0.2,
			},
		},
	},
	-- a cold morning: slow snow, mist round the ankles
	frost = {
		light = Color3.fromRGB(170, 215, 255),
		brightness = 0.6,
		layers = {
			{
				place = "body",
				texture = Common.SPARKLE,
				from = Color3.fromRGB(235, 248, 255),
				to = Color3.fromRGB(150, 200, 250),
				size = 0.85,
				rate = 19.6,
				life = 3,
				rise = -0.8,
				drift = 0.4,
				glow = 0.8,
				spin = 60,
			},
			{
				place = "feet",
				texture = Common.SMOKE,
				from = Color3.fromRGB(200, 228, 250),
				size = 2.6,
				rate = 5,
				life = 2.8,
				rise = 0.1,
				drift = 0.5,
				glow = 0.3,
				faint = 0.56,
				spin = 15,
			},
			{
				place = "floor",
				texture = Common.RING,
				from = Color3.fromRGB(170, 215, 255),
				size = 5,
				rate = 0.64,
				life = 3,
				glow = 1,
				faint = 0.2,
			},
		},
	},
	-- a good night at the tables: green light and the odd chip thrown up
	lucky = {
		light = Color3.fromRGB(130, 230, 140),
		brightness = 0.6,
		layers = {
			{
				place = "body",
				texture = Common.MOTE,
				from = Color3.fromRGB(190, 255, 170),
				to = Color3.fromRGB(60, 190, 100),
				size = 0.67,
				rate = 22.4,
				life = 2.6,
				rise = 1.1,
				drift = 0.6,
				glow = 1,
			},
			{
				place = "feet",
				texture = Common.CHIP,
				from = Color3.fromRGB(120, 220, 140),
				size = 0.93,
				rate = 1.6,
				life = 2.2,
				rise = 2.2,
				drift = 0.5,
				glow = 0.35,
				spin = 240,
			},
			{
				place = "floor",
				texture = Common.RING,
				from = Color3.fromRGB(110, 220, 130),
				size = 5,
				rate = 0.64,
				life = 3,
				glow = 1,
				faint = 0.2,
			},
		},
	},
	-- after hours: violet smoke curling up, a few stars in it
	midnight = {
		light = Color3.fromRGB(140, 100, 220),
		brightness = 0.5,
		layers = {
			{
				place = "feet",
				texture = Common.SMOKE,
				from = Color3.fromRGB(120, 80, 200),
				to = Color3.fromRGB(40, 26, 80),
				size = 3,
				rate = 7,
				life = 3,
				rise = 0.7,
				drift = 0.4,
				glow = 0.2,
				faint = 0.38,
				spin = 20,
			},
			{
				place = "body",
				texture = Common.SPARKLE,
				from = Color3.fromRGB(220, 200, 255),
				size = 0.61,
				rate = 11.2,
				life = 2.6,
				rise = 0.5,
				drift = 0.3,
				glow = 1,
				spin = 40,
			},
			{
				place = "floor",
				texture = Common.RING,
				from = Color3.fromRGB(130, 90, 220),
				size = 5.6,
				rate = 0.56,
				life = 3.4,
				glow = 1,
				faint = 0.2,
			},
		},
	},
	-- old money: gold dust, a halo, gold on the floor
	royal = {
		light = GOLD,
		brightness = 1,
		layers = {
			{
				place = "body",
				texture = Common.MOTE,
				from = Color3.fromRGB(255, 236, 170),
				to = GOLD,
				size = 0.53,
				rate = 42,
				life = 2.8,
				rise = 0.6,
				drift = 0.5,
				glow = 1,
			},
			{
				place = "crown",
				texture = Common.RING,
				from = Color3.fromRGB(255, 226, 150),
				size = 2.3,
				rate = 1.2,
				life = 1.8,
				glow = 1,
				faint = 0.25,
			},
			{
				place = "floor",
				texture = Common.RING,
				from = GOLD,
				size = 6,
				rate = 0.8,
				life = 2.8,
				glow = 1,
				faint = 0.2,
			},
		},
	},
	-- the whole deck: suits drifting up round you
	fullhouse = {
		light = CREAM,
		brightness = 0.7,
		layers = {
			{
				place = "body",
				texture = Common.SUITS,
				sheet = true,
				from = CREAM,
				size = 1.12,
				rate = 5,
				life = 3.2,
				rise = 0.9,
				drift = 0.4,
				glow = 0.5,
				spin = 25,
			},
			{
				place = "body",
				texture = Common.SUITS,
				sheet = true,
				from = WINE,
				size = 1.12,
				rate = 5,
				life = 3.2,
				rise = 0.9,
				drift = 0.4,
				glow = 0.6,
				spin = 25,
			},
			{
				place = "body",
				texture = Common.MOTE,
				from = GOLD,
				size = 0.43,
				rate = 16.8,
				life = 2.4,
				rise = 0.7,
				drift = 0.5,
				glow = 1,
			},
			{
				place = "floor",
				texture = Common.RING,
				from = GOLD,
				size = 5.4,
				rate = 0.72,
				life = 2.8,
				glow = 1,
				faint = 0.2,
			},
		},
	},
	-- the big spender: chips tumbling up in gold light, a halo, the lot
	highroller = {
		light = GOLD,
		brightness = 1.1,
		layers = {
			{
				place = "feet",
				texture = Common.CHIP,
				from = GOLD,
				size = 1.05,
				rate = 2.4,
				life = 2.6,
				rise = 2.4,
				drift = 0.7,
				glow = 0.5,
				spin = 300,
			},
			{
				place = "feet",
				texture = Common.CHIP,
				from = WINE,
				size = 1.05,
				rate = 1.6,
				life = 2.6,
				rise = 2.4,
				drift = 0.7,
				glow = 0.4,
				spin = 300,
			},
			{
				place = "body",
				texture = Common.MOTE,
				from = Color3.fromRGB(255, 236, 170),
				to = GOLD,
				size = 0.58,
				rate = 36.4,
				life = 2.6,
				rise = 0.8,
				drift = 0.6,
				glow = 1,
			},
			{
				place = "crown",
				texture = Common.RING,
				from = Color3.fromRGB(255, 226, 150),
				size = 2.4,
				rate = 1.2,
				life = 1.8,
				glow = 1,
				faint = 0.2,
			},
			{
				place = "floor",
				texture = Common.RING,
				from = GOLD,
				size = 6.6,
				rate = 1.12,
				life = 2.6,
				glow = 1,
				faint = 0.2,
			},
		},
	},
}

return AuraList
