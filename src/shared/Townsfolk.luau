--!strict
--[[
	Townsfolk — the animals who stand about the square, and what they have to say.

	Each is one of the shop's characters, standing at `at` (x and z; the server finds
	the ground) and facing `toward`. Walk up and talk: each press of Talk plays the next
	of their `chats` in turn, a few short lines apiece. What they say is how a new
	player finds out where things are and how the game goes, so keep lines short, true
	to the rules, and in that animal's voice.
]]

export type Local = {
	id: string, -- also the character whose look they have (Animal.Presets)
	name: string,
	at: Vector3,
	toward: Vector3,
	chats: { { string } },
}

local Townsfolk = {}

Townsfolk.FOLDER = "ThreesTownsfolk" -- in the workspace
Townsfolk.ID = "Townsfolk" -- attribute on each model: which Local it is

Townsfolk.LOCALS = {
	{
		id = "mittens",
		name = "Mittens",
		at = Vector3.new(7, 0, 37),
		toward = Vector3.new(0, 0, 46),
		chats = {
			{
				"Oh! A new face. Welcome to Threes Square.",
				"The card club is straight ahead, past the fountain.",
				"Bruno is on the door. He looks stern. He is not.",
			},
			{
				"Come back every day. The DAILY button pays out chips.",
				"Seven days in a row pays the most. I have never managed seven.",
			},
			{ "I lost to Clover again. She counts cards. I count naps." },
		},
	},
	{
		id = "bruno",
		name = "Bruno",
		at = Vector3.new(11, 0, -50),
		toward = Vector3.new(4, 0, -30),
		chats = {
			{
				"Evening. Tables are inside. Sit in any chair and tap the deck.",
				"The aim is simple: be the first with no cards left.",
				"Play a card as high as the pile or higher. If you cannot, the pile is yours.",
			},
			{
				"A 2 goes on anything. A 10 clears the whole pile away.",
				"Four of a kind clears it too. That one always gets a cheer.",
			},
			{ "Empty chairs? The house plays them. We do not mind losing. Much." },
		},
	},
	{
		id = "rusty",
		name = "Rusty",
		at = Vector3.new(49, 0, 10),
		toward = Vector3.new(30, 0, 6),
		chats = {
			{
				"Psst. You. Yes, you. That fur could use a little something.",
				"The Wardrobe is right behind me. Fur, eyes, scarves, the lot.",
				"Try anything on for free. Chips only change paws when you buy.",
			},
			{ "Winning pays chips. Losing pays a few too. Looking good costs them." },
			{ "I have nine scarves. I wear the red one. A fox knows his colour." },
		},
	},
	{
		id = "clover",
		name = "Clover",
		at = Vector3.new(-10, 0, 9),
		toward = Vector3.new(-4, 0, 24),
		chats = {
			{
				"A tip, since you asked nicely. You did ask nicely.",
				"Save your best three cards at the start. You will need them at the end.",
				"A 2 or a 10 saved is worth more than any ace.",
			},
			{
				"When a 7 is on top, the next card must be 7 or LOWER.",
				"Everyone forgets. Then they take the pile. Then they remember.",
			},
			{ "Your last three cards are face down. Nobody knows what they are. Not even me." },
		},
	},
} :: { Local }

function Townsfolk.find(id: string): Local?
	for _, one in ipairs(Townsfolk.LOCALS) do
		if one.id == id then
			return one
		end
	end
	return nil
end

return Townsfolk
