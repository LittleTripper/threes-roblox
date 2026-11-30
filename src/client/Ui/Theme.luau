--!strict
--[[
	Theme — every colour, font and spring feel the screens use, in one place.

	Screens never write a colour or a spring number of their own: they name one from
	here, so the whole game changes together.
]]

local Theme = {
	-- surfaces
	night = Color3.fromRGB(24, 12, 16), -- panels
	wine = Color3.fromRGB(84, 22, 30),
	wineDeep = Color3.fromRGB(46, 16, 22), -- buttons at rest
	wineLit = Color3.fromRGB(104, 34, 42), -- buttons under the pointer
	shadow = Color3.fromRGB(8, 4, 6), -- the lip under a button is its face mixed with this
	black = Color3.new(0, 0, 0),

	-- ink
	gold = Color3.fromRGB(226, 184, 84),
	goldLit = Color3.fromRGB(244, 208, 116),
	cream = Color3.fromRGB(244, 232, 208),
	muted = Color3.fromRGB(170, 150, 130),
	inkOnGold = Color3.fromRGB(40, 20, 14),

	-- meaning
	good = Color3.fromRGB(58, 150, 110),
	bad = Color3.fromRGB(196, 62, 62),
	dim = Color3.fromRGB(58, 44, 46), -- a button that cannot be used

	serif = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold),
	sans = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold),
	sansLight = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium),

	-- How things move. tension is how hard a spring pulls, friction how fast it settles.
	spring = table.freeze({
		press = table.freeze({ tension = 600, friction = 30 }), -- a button going down: fast, no wobble
		pop = table.freeze({ tension = 400, friction = 18 }), -- a size bump that overshoots once
		shake = table.freeze({ tension = 900, friction = 14 }), -- a "no": quick side to side
		slide = table.freeze({ tension = 260, friction = 22 }), -- things arriving
		drop = table.freeze({ tension = 260, friction = 18 }), -- panels arriving, with a small bounce
		colour = table.freeze({ tension = 300, friction = 30 }),
		fade = table.freeze({ tension = 200, friction = 26 }),
		count = table.freeze({ tension = 170, friction = 26 }), -- numbers rolling to a new value
		drift = table.freeze({ tension = 60, friction = 14 }), -- a popup floating upward
	}),

	STAGGER = 0.05, -- seconds between neighbours arriving one after another
}

return table.freeze(Theme)
