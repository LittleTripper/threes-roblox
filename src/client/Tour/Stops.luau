--!strict
--[[
	Stops — what the first-visit tour shows and says, in order.

	Each stop is somewhere for the camera to stand, something for it to look at, a
	title and one or two sentences. The words are the fuller explanation of the game
	that the How to Play card has no room for.

	The stops that explain the game are filmed at the example table (see Example), where
	a hand is laid out to look at. Their two points are measured from the middle of its
	felt, with +Z toward the empty chair whose cards are "yours". The picture is the band
	between the film bars, which sits high on the screen, so these cameras look at a
	point below and in front of their subject to lift it into that band.
]]

export type Stop = {
	from: Vector3, -- where the camera stands
	at: Vector3, -- what it looks at
	atExample: boolean?, -- both are measured from the example table, not the map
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
		from = Vector3.new(0, 9, 13.5),
		at = Vector3.new(0, 0, 4.3),
		atExample = true,
		title = "THE AIM",
		body = "Be the first to get rid of all your cards. On your turn, play a card as high as the top card of the pile, or higher. Here the top card is a 9, so the jack would do. If you cannot play, you take the whole pile.",
	},
	{
		from = Vector3.new(0.3, 5.5, 10.5),
		at = Vector3.new(0.3, 0, 6.2),
		atExample = true,
		title = "THREE SPECIAL CARDS",
		body = "A 2 goes on any card. After a 7, the next card must be a 7 or lower. A 10 clears the pile, and you go again. Each one is marked, so you can always find them in your hand.",
	},
	{
		from = Vector3.new(-3.6, 5.4, 7.6),
		at = Vector3.new(-0.6, 0, 3.5),
		atExample = true,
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
