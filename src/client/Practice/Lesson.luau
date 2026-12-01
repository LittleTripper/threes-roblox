--!strict
--[[
	Lesson — the practice game, move by move.

	A new player is walked through a game by the house animal they are playing, who
	talks them through it. The cards are fixed, so every move below is known in
	advance; each has a short title and what the animal says: what to do, and why. The lesson is in two parts: the start of a game,
	then (skipping ahead) the end of one.

	Steps:
		who = "coach"   talk only; the player presses the button to go on
		who = "you"     the player must make this move (nothing else is accepted)
		who = "them"    the opponent makes this move after a pause
	Moves: "save" (choose saved cards), "play", "pickup", "flip". `ranks` are the
	numbers of the cards (J 11, Q 12, K 13, A 14); for a flip, the number the turned
	card will show.

	The cards dealt are set out at the bottom. Practice checks every move against the
	real rules as it goes, so a slip in this file shows up as an error in the output.
]]

export type Step = {
	who: "coach" | "you" | "them",
	act: ("save" | "play" | "pickup" | "flip")?,
	ranks: { number }?,
	title: string,
	say: string,
	button: string?, -- for a "coach" step
	part: number?, -- set on the first step of a part: which deal to set the table to
}

local J, Q, K, A = 11, 12, 13, 14

local Lesson = {}

Lesson.OPPONENT = "bruno" -- the character item who plays against you
Lesson.OPPONENT_NAME = "Bruno"

Lesson.steps = {
	{
		who = "coach",
		part = 1,
		title = "A PRACTICE GAME",
		say = "Hello! I'm Bruno. Let's play a hand together, and I'll show you how Threes works. The aim is to get rid of all your cards before I do.",
		button = "START",
	},
	{
		who = "you",
		act = "save",
		ranks = { A, 10, 2 },
		title = "SAVE THREE CARDS",
		say = "You have six cards. Three get put aside for the end of the game, so save your best ones: the ace, the 10 and the 2. Tap each of them.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 3 },
		title = "THE LOWEST CARD STARTS",
		say = "Whoever holds the lowest card goes first, and that's your 3. Tap it to pull it out, then tap it again to play it.",
	},
	{
		who = "them",
		act = "play",
		ranks = { 4 },
		title = "BRUNO'S TURN",
		say = "My turn. Each card has to be as high as the one before it, or higher, so I'll play a 4. After every turn we draw back up to three cards.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 6 },
		title = "AS HIGH, OR HIGHER",
		say = "The pile shows my 4. Your 6 and your 8s would all work. Play the lowest card that works and keep the high ones for later. Go on, play the 6.",
	},
	{
		who = "them",
		act = "play",
		ranks = { 7 },
		title = "A SPECIAL CARD: THE 7",
		say = "Here's a special card: a 7. After a 7, the next card has to be a 7 or lower. Ha!",
	},
	{
		who = "you",
		act = "play",
		ranks = { 2 },
		title = "A SPECIAL CARD: THE 2",
		say = "Your 8s are too high to follow my 7. But a 2 goes on anything, and then I can play anything too. Play your 2.",
	},
	{
		who = "them",
		act = "play",
		ranks = { J },
		title = "BRUNO'S TURN",
		say = "Thank you! After a 2 I can play whatever I like, so here is a jack.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 10 },
		title = "A SPECIAL CARD: THE 10",
		say = "Your 8s can't beat my jack. But a 10 goes on anything, clears the whole pile, and gives you another turn. Play the 10!",
	},
	{
		who = "you",
		act = "play",
		ranks = { 8, 8 },
		title = "TWO AT ONCE",
		say = "The pile is empty, so anything goes. Cards of the same number can go down together. Tap both 8s to pull them out, then tap one of them again.",
	},
	{
		who = "them",
		act = "play",
		ranks = { 9 },
		title = "BRUNO'S TURN",
		say = "Two at once. Nicely done! I'll put a 9 on them.",
	},
	{
		who = "you",
		act = "play",
		ranks = { Q },
		title = "ONLY ONE CARD WORKS",
		say = "Your 4 and your 5 are too low to follow a 9. Only your queen will do, so play it.",
	},
	{
		who = "them",
		act = "pickup",
		title = "BRUNO TAKES THE PILE",
		say = "Oh no. I have nothing as high as a queen, so I have to take the whole pile into my hand. Making the other player pick up is how you get ahead.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 4 },
		title = "AN EMPTY PILE",
		say = "Now you may play anything. Get rid of a low card while you can: play the 4.",
	},
	{
		who = "them",
		act = "play",
		ranks = { Q },
		title = "BRUNO'S TURN",
		say = "I'll play the queen I just picked up.",
	},
	{
		who = "you",
		act = "pickup",
		title = "WHEN YOU CANNOT PLAY",
		say = "Now it's your turn to be stuck. Nothing in your hand is as high as a queen, so you must take the pile. Tap it. It happens to everyone, and you can play those cards again later.",
	},
	{
		who = "coach",
		title = "NOW, THE END OF A GAME",
		say = "That's most of Threes! Now let's skip ahead to the end of a game, when the deck has run out and the cards you saved come into play.",
		button = "CONTINUE",
	},
	{
		who = "you",
		part = 2,
		act = "play",
		ranks = { 9 },
		title = "YOUR LAST CARD IN HAND",
		say = "The deck is empty. Play your 9. Once your hand is empty, the three cards you saved come into your hand.",
	},
	{
		who = "them",
		act = "play",
		ranks = { J },
		title = "BRUNO'S TURN",
		say = "I'll play a jack.",
	},
	{
		who = "you",
		act = "play",
		ranks = { K },
		title = "YOUR SAVED CARDS",
		say = "These are the cards you saved at the start. Beat my jack with your king.",
	},
	{
		who = "them",
		act = "pickup",
		title = "BRUNO TAKES THE PILE",
		say = "I can't beat a king, so I pick up again.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 2 },
		title = "ANYTHING GOES",
		say = "The pile is empty. Play your 2, and keep the 10 for when you need it.",
	},
	{
		who = "them",
		act = "play",
		ranks = { 5 },
		title = "BRUNO'S TURN",
		say = "Here's a 5.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 10 },
		title = "CLEAR THE PILE",
		say = "Play the 10. It clears the pile and you go again.",
	},
	{
		who = "you",
		act = "flip",
		ranks = { 7 },
		title = "THE FACE-DOWN CARDS",
		say = "Your hand and your saved cards are gone. Only the three face-down cards are left, and neither of us knows what they are. Tap one to turn it over.",
	},
	{
		who = "them",
		act = "play",
		ranks = { 6 },
		title = "BRUNO'S TURN",
		say = "It was a 7, so I have to play a 7 or lower. Here's a 6.",
	},
	{
		who = "you",
		act = "flip",
		ranks = { A },
		title = "TURN ANOTHER",
		say = "Tap another face-down card. If it's high enough, it gets played. If it's too low, you take the pile.",
	},
	{
		who = "them",
		act = "pickup",
		title = "BRUNO TAKES THE PILE",
		say = "An ace! I can't beat that. I have to pick up.",
	},
	{
		who = "you",
		act = "flip",
		ranks = { Q },
		title = "ONE CARD LEFT",
		say = "One card left. Turn it over to win!",
	},
	{
		who = "coach",
		title = "YOU WIN!",
		say = "You win! The first player out of cards wins the game. You're ready: walk into the club and sit at any table. Good luck!",
		button = "FINISH",
	},
} :: { Step }

-- Part 1: a fresh deal. Cards are listed in the order they are dealt and then drawn.
Lesson.deal = {
	yourDowns = { K, 9, J },
	theirDowns = { 6, 3, A },
	yourHand = { 3, 6, 8, 2, 10, A },
	theirHand = { 4, 5, 7, Q, K, 9 },
	theirSaved = { Q, K, 9 },
	-- drawn one at a time as hands are topped up, whoever's turn it is
	draws = { 8, J, 2, 9, 10, 3, 5, 4, Q, 6, 6, 5 },
}

-- Part 2: late in a game, the deck gone.
Lesson.endgame = {
	yourHand = { 9 },
	yourSaved = { K, 10, 2 },
	yourDowns = { 7, A, Q },
	theirHand = { J, 5, 6 },
	theirSaved = { Q, K, 9 },
	theirDowns = { 3, 4, 8 },
}

return Lesson
