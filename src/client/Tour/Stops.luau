--!strict
--[[
	Stops — what the first-visit tour shows and says, in order.

	Each stop is somewhere for the camera to stand, something for it to look at, a
	title and one or two sentences. The words are the fuller explanation of the game
	that the How to Play card has no room for.
]]

export type Stop = {
	from: Vector3, -- where the camera stands
	at: Vector3, -- what it looks at
	title: string,
	body: string,
}

local Stops: { Stop } = {
	{
		from = Vector3.new(0, 17, 54),
		at = Vector3.new(0, 6, -40),
		title = "WELCOME TO THREES",
		body = "This is a card club on a quiet square. Play cards with your friends, or against the house.",
	},
	{
		from = Vector3.new(4, 7, -24),
		at = Vector3.new(0, 13, -58),
		title = "THE CLUB",
		body = "Walk in, find a free chair and sit down. The house animals play the empty seats, unless you switch them off.",
	},
	{
		from = Vector3.new(12, 10, -69),
		at = Vector3.new(21, 3.5, -78.5),
		title = "THE AIM",
		body = "Be the first to get rid of all your cards. On your turn, play a card as high as the top of the pile, or higher. If you cannot, you take the whole pile.",
	},
	{
		from = Vector3.new(-11.6, 5.2, -30.5),
		at = Vector3.new(-15, 4.6, -40),
		title = "THREE SPECIAL CARDS",
		body = "A 2 goes on anything. After a 7, the next card must be a 7 or lower. A 10 clears the pile, and you go again.",
	},
	{
		from = Vector3.new(21, 11.5, -70),
		at = Vector3.new(21, 3.5, -78.5),
		title = "YOUR SAVED CARDS",
		body = "You start with three cards face down and choose three more to save on top of them. When your hand and the deck run out, you play the saved cards, then the face-down ones without looking.",
	},
	{
		from = Vector3.new(38, 8, 4),
		at = Vector3.new(74, 6.5, 0),
		title = "THE WARDROBE",
		body = "Every game earns chips. Spend them here on characters, auras, hats and win moments.",
	},
}

return Stops
