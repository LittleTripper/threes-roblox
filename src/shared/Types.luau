--!strict
--[[
	Types — the data shapes shared by the rules, the server, the bot and the client.

	Nothing here exists at run time. Import with:
		local Types = require(script.Parent.Types)
		type Card = Types.Card
]]

-- rank: 2..14 (11 J, 12 Q, 13 K, 14 A).  suit: 1..4 (spades, hearts, diamonds, clubs).  id: 1..52.
export type Card = {
	id: number,
	rank: number,
	suit: number,
}

export type Config = {
	handSize: number, -- cards you draw back up to while the draw pile lasts
	upCount: number,
	downCount: number,
	resetRank: number, -- playable on anything; the next player may play anything
	lowRank: number, -- the next card must be this rank or lower
	burnRank: number, -- playable on anything; clears the pile; play again
	fourOfAKindBurns: boolean,
	voluntaryPickup: boolean, -- a player may take the pile even when they could play
}

export type Phase = "setup" | "play" | "over"

-- "hand": plays from the hand.  "down": must flip a face-down card.  "done": out of cards.
export type Stage = "hand" | "down" | "done"

-- Returns an integer in 1..n.
export type Rng = (n: number) -> number

export type PlayerState = {
	hand: { Card },
	ups: { Card },
	downs: { Card | false }, -- false marks a slot whose card has been flipped
	upsChosen: boolean,
}

export type GameState = {
	config: Config,
	rng: Rng,
	players: { PlayerState },
	absent: { [number]: boolean }, -- seats nobody plays this game: no cards, no turns
	draw: { Card },
	pile: { Card },
	burned: { Card },
	phase: Phase,
	turn: number, -- seat whose move it is; 0 during setup
	turnCount: number,
	openingRank: number?, -- set for the very first play only
	winner: number?,
}

export type EventType =
	"upsChosen"
	| "begin"
	| "turn"
	| "play"
	| "burn"
	| "draw"
	| "takeUps"
	| "flipFail"
	| "pickup"
	| "win"
	| "reveal"

export type BurnReason = "ten" | "fourOfAKind"

-- One thing that happened, in the order the client should show it. Which optional
-- fields are present depends on `type`:
--   play      cards, from ("hand" | "down"), slot (when from a face-down card)
--   burn      reason, count
--   draw      cards (to the player who drew) or count (to everyone else)
--   takeUps   cards
--   flipFail  card, slot
--   pickup    cards
--   turn      extra (true when the same player goes again)
--   begin     openingRank
--   reveal    card, slot (a face-down card still on the table when the game ended)
export type GameEvent = {
	type: EventType,
	player: number,
	cards: { Card }?,
	card: Card?,
	from: ("hand" | "down")?,
	slot: number?,
	reason: BurnReason?,
	count: number?,
	extra: boolean?,
	openingRank: number?,
}

-- What one seat looks like to a viewer. `hand` is present only in the viewer's own entry.
export type PlayerView = {
	handCount: number,
	ups: { Card },
	upsChosen: boolean,
	downs: { boolean }, -- true where a face-down card is still on the table
	revealed: { Card | false }?, -- once the game is over: what each of those cards was
	stage: Stage,
	hand: { Card }?,
}

-- The game as one viewer is allowed to see it. The last three fields are present
-- only while it is the viewer's move.
export type View = {
	phase: Phase,
	turn: number,
	winner: number?,
	openingRank: number?,
	drawCount: number,
	burnedCount: number,
	pileCount: number,
	pileTop: { Card }, -- the newest cards on the pile, oldest first (at most four)
	pile: { Card },
	players: { PlayerView },
	you: number?,
	legalRanks: { number }?,
	canPickUp: boolean?,
	mustFlip: boolean?,
}

-- Every rules action answers with the events it caused, or the reason it was refused.
-- A Refusal is one of these keys, which the client turns into a sentence:
--   NotSetupPhase  NoSuchPlayer  AlreadyChosen  ChooseExactlyThree  InvalidCard
--   NotPlaying  NotYourTurn  InvalidCards  NotInHand  MustMatchRank
--   MustOpenWithLowest  SevenNeedsLower  TooLow  PlayYourHandFirst  NoCardThere  YouCanPlay
-- (Kept as `string` rather than a union of literals: the type checker widens literal
-- unions to `string` when they cross a module boundary, which made every caller fail.)
export type Refusal = string

----------------------------------------------------------------------
-- What travels over the remotes
----------------------------------------------------------------------

-- Client -> server, on the Action remote: Action(kind, payload)
--   "ready"      deal me in (while the table waits)
--   "newGame"    clear a finished game
--   "leave"      stand up
--   "sync"       send me the current state again
--   "chooseUps"  payload { id, id, id }
--   "play"       payload { id, ... } (1 to 4 cards of one number)
--   "flip"       payload slot
--   "pickup"
export type ActionKind = "ready" | "newGame" | "leave" | "sync" | "chooseUps" | "play" | "flip" | "pickup"

-- One seat as everyone at the table sees it.
export type SeatInfo = {
	name: string,
	isBot: boolean,
	empty: boolean, -- nobody there, and nobody playing for them
	ready: boolean,
	vip: boolean?, -- the player there holds the VIP pass: their name is shown in gold
}

-- Server -> client, on the State remote: State(view, events, names, meta)
-- `view` is nil while the table waits for a game. `meta.left` means you are no longer seated.
export type TableMeta = {
	tableName: string?,
	seat: number?,
	waiting: boolean?,
	seats: { SeatInfo }?,
	houseFills: boolean?, -- empty seats will be played by the house animals
	perks: boolean?, -- perks may be used at this table
	left: boolean?,
}

----------------------------------------------------------------------
-- the wardrobe
----------------------------------------------------------------------

-- What an item changes: who you are at the table, the glow around you, or what is on your head.
-- (Declared as string: see ItemKind's values in Catalog.)
export type ItemKind = string

-- A character's colours. Anything left out keeps the house animal's own.
export type Tint = { fur: Color3?, clothes: Color3?, bow: Color3?, accent: Color3?, ears: Color3? }

export type Item = {
	id: string,
	kind: ItemKind,
	name: string,
	price: number, -- in chips
	bot: number?, -- characters: which of the table's animals this is built from
	tint: Tint?, -- characters: its own colours, when it is not the house animal itself
	color: Color3?, -- layers: the colour this one gives (a fur, a top, a scarf)
	picture: string?, -- layers: which picture it is (a key of Animal/Pictures), or "none"
}

-- What an animal looks like: a species and the layers painted on it. Colours left out
-- are fur; names are keys of Animal/Pictures.
export type AnimalLook = {
	species: string, -- "cat" | "fox" | "bunny" | "bear": which ears and tail
	fur: Color3,
	ears: Color3, -- the lining of the ears
	pattern: string?, -- fur markings on the head
	patternColor: Color3?,
	eyes: string,
	mouth: string,
	blush: boolean?,
	belly: Color3?, -- a paler belly (shows when no top covers it)
	top: Color3?, -- a top in this colour; none means bare fur
	sleeves: boolean?, -- the top's sleeves cover the arms
	print: string?, -- what is printed on the front of the top (or the fur)
	printColor: Color3?,
	neck: string?, -- a scarf or bow tie
	neckColor: Color3?,
	bottoms: Color3?, -- trousers in this colour
}

-- Chips for Robux. `product` is the developer product's id on Roblox.
export type ChipPack = { product: number, chips: number, name: string, robux: number }

-- Everything saved about a player.
export type Profile = {
	chips: number,
	owned: { [string]: boolean }, -- by item id
	wearing: { [ItemKind]: string }, -- item id per kind; nothing for a kind means your own look
	receipts: { string }, -- the last Robux purchases already paid out
	daily: DailyRecord,
	toured: boolean, -- has been shown (or has skipped) the first-visit tour
}

-- The daily reward: `day` is the last day claimed (days since 1970, UTC; 0 for never)
-- and `streak` how many days in a row that made, counted 1 to 7 and round again.
export type DailyRecord = { day: number, streak: number }

-- Server -> client, on the Profile remote: Profile(profile, note)
-- `note` says what just happened, when something did.
export type ProfileNote = {
	earned: number?, -- chips just added,
	won: boolean?, -- for winning (otherwise for playing),
	bought: boolean?, -- or for Robux
	refused: string?, -- why a wardrobe request was turned down
	daily: boolean?, -- the chips were today's daily reward
}

return nil
