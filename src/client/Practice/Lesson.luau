--!strict
--[[
	Lesson — the practice game, move by move.

	A new player is walked through a game by the house animal they are playing, who
	talks them through it. The cards are fixed, so every move below is known in
	advance; each has a short title and what the animal says: what to do. Where the
	reason matters it is given apart, as `why`, and shown in its own box once the animal
	has spoken. The lesson is in two parts: the start of a game, then (skipping ahead)
	the end of one.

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
	why: string?, -- the reason for the move, or what the rule behind it is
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
		say = "Hello! I'm Bruno. Let's play a hand together, and I'll show you how Threes works. You win by getting rid of all your cards before I do.",
		button = "START",
	},
	{
		who = "you",
		act = "save",
		ranks = { A, 10, 2 },
		title = "SAVE THREE CARDS",
		say = "You have six cards. Three of them are put aside until the end of the game. Tap the ace, the 10 and the 2 to save them.",
		why = "You finish the game with your saved cards, so save your strongest: high cards, and the special 2 and 10.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 3 },
		title = "THE LOWEST CARD STARTS",
		say = "Whoever holds the lowest card starts, and that's your 3. Tap it once to pull it out, then tap it again to play it.",
		why = "Played cards go on the pile in the middle. Only the card on top of the pile matters: it decides what may be played next.",
	},
	{
		who = "them",
		act = "play",
		ranks = { 4 },
		title = "BRUNO'S TURN",
		say = "My turn. I have to play a card as high as the top card of the pile, or higher. The top card is your 3, so my 4 will do.",
		why = "After playing, each of us draws from the deck until we hold three cards again.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 6 },
		title = "AS HIGH, OR HIGHER",
		say = "Now my 4 is on top, so you need a 4 or higher. Your 6 and both of your 8s would work. Play the 6.",
		why = "Play the lowest card that works. High cards are the hardest to beat, so keep them for when you need them.",
	},
	{
		who = "them",
		act = "play",
		ranks = { 7 },
		title = "A SPECIAL CARD: THE 7",
		say = "Here's a special card: a 7. It turns the rule upside down for one turn. The next card has to be a 7 or lower. Ha!",
	},
	{
		who = "you",
		act = "play",
		ranks = { 2 },
		title = "A SPECIAL CARD: THE 2",
		say = "Your 8s are too high to go on my 7. Play your 2: a 2 can go on any card.",
		why = "A 2 also starts the pile afresh: whoever plays next may play any card they like.",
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
		say = "My jack is on top, and your 8s are too low to go on it. Play your 10: a 10 can go on any card.",
		why = "A 10 clears the pile. Every card in it is thrown out of the game, and you get another turn straight away.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 8, 8 },
		title = "TWO AT ONCE",
		say = "The pile is empty, so any card will do. Cards of the same number can go down together. Tap both 8s to pull them out, then tap one of them again.",
		why = "Playing two at once gets rid of cards faster. Four of the same number in a row clear the pile, just like a 10.",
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
		say = "My 9 is on top. Your 4 and your 5 are too low, so only your queen can be played. Play it.",
	},
	{
		who = "them",
		act = "pickup",
		title = "BRUNO TAKES THE PILE",
		say = "Oh no. Nothing in my hand is as high as your queen, so I must take the pile. Watch: every card in it goes into my hand.",
		why = "Taking the pile sets you back. I now hold all of those cards and must play every one of them again. Making the other player take the pile is how you get ahead.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 4 },
		title = "AN EMPTY PILE",
		say = "I took the pile, so it is empty and you may play anything. Play your 4.",
		why = "An empty pile is the best time to get rid of a low card. Low cards are the hardest to play later.",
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
		say = "Now you are stuck. My queen is on top, and nothing in your hand is as high. Tap the pile to take it.",
		why = "Nobody can skip a turn. If you cannot play, the whole pile goes into your hand, and you must play those cards again. It happens to everyone.",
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
		say = "The deck has run out, so nobody draws any more. Play your 9: it is the last card in your hand.",
		why = "When your hand is empty and the deck is gone, your three saved cards become your hand.",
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
		say = "These are the three cards you saved at the start. My jack is on top, so beat it with your king.",
	},
	{
		who = "them",
		act = "pickup",
		title = "BRUNO TAKES THE PILE",
		say = "I can't beat a king, so the whole pile comes to me again.",
	},
	{
		who = "you",
		act = "play",
		ranks = { 2 },
		title = "ANYTHING GOES",
		say = "The pile is empty. Play your 2, and keep the 10.",
		why = "Keep the 10 for last. It can go on any card, clears the pile and gives you another turn.",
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
		say = "Play the 10. It clears the pile, and you go again.",
	},
	{
		who = "you",
		act = "flip",
		ranks = { 7 },
		title = "THE FACE-DOWN CARDS",
		say = "Your hand and your saved cards are gone. Only your three face-down cards are left, and nobody knows what they are. Tap one to turn it over.",
		why = "A face-down card is a gamble. If it can go on the pile, it is played. If it cannot, you take the pile.",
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
		say = "Tap another face-down card.",
	},
	{
		who = "them",
		act = "pickup",
		title = "BRUNO TAKES THE PILE",
		say = "An ace! I can't beat that. I have to take the pile.",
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
