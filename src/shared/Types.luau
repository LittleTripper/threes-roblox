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
export type Refusal =
	"NotSetupPhase"
	| "NoSuchPlayer"
	| "AlreadyChosen"
	| "ChooseExactlyThree"
	| "InvalidCard"
	| "NotPlaying"
	| "NotYourTurn"
	| "InvalidCards"
	| "NotInHand"
	| "MustMatchRank"
	| "MustOpenWithLowest"
	| "SevenNeedsLower"
	| "TooLow"
	| "PlayYourHandFirst"
	| "NoCardThere"
	| "YouCanPlay"

return nil
