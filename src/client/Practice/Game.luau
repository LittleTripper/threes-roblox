--!strict
--[[
	Game — the practice game's cards and moves, with nothing drawn.

	Sets the table for each part of the lesson (a stacked deck for the start of a
	game, a hand-built position for the end of one) and makes each step's move by the
	real rules. Practice uses it to run the lesson on screen; LessonTests uses it to
	play the whole lesson through and prove every step is a legal move.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Actions = require(shared:WaitForChild("Actions"))
local Rules = require(shared:WaitForChild("ThreesRules"))
local Types = require(shared:WaitForChild("Types"))

local Lesson = require(script.Parent.Lesson)

type Card = Types.Card
type GameState = Types.GameState
type GameEvent = Types.GameEvent
type Step = Lesson.Step

local Game = {}

Game.YOU, Game.THEM, Game.SEATS = 1, 3, 4 -- you sit opposite your opponent at a table for four
local YOU, THEM, SEATS = Game.YOU, Game.THEM, Game.SEATS
local ABSENT = { [2] = true, [4] = true }

-- Hands out real cards for a list of numbers, never the same card twice.
local function dealer(cards: { Card }): (ranks: { number }) -> { Card }
	local byRank: { [number]: { Card } } = {}
	for _, card in ipairs(cards) do
		local list = byRank[card.rank] or {}
		byRank[card.rank] = list
		table.insert(list, card)
	end
	return function(ranks: { number }): { Card }
		local out: { Card } = {}
		for _, rank in ipairs(ranks) do
			local card = table.remove(byRank[rank] or {})
			assert(card, "the lesson uses more than four cards numbered " .. rank)
			table.insert(out, card)
		end
		return out
	end
end

-- The deck stacked so that part 1 deals and draws as Lesson.deal says.
local function stackedDeck(): { { number } }
	local deal = Lesson.deal
	local order: { number } = {}
	for i = 1, 3 do
		table.insert(order, deal.yourDowns[i])
		table.insert(order, deal.theirDowns[i])
	end
	for i = 1, 6 do
		table.insert(order, deal.yourHand[i])
		table.insert(order, deal.theirHand[i])
	end
	for _, rank in ipairs(deal.draws) do
		table.insert(order, rank)
	end
	local used: { [number]: number } = {}
	local taken: { { number } } = {}
	local spoken: { [number]: boolean } = {}
	for _, rank in ipairs(order) do
		local suit = (used[rank] or 0) + 1
		assert(suit <= 4, "the lesson deals more than four cards numbered " .. rank)
		used[rank] = suit
		spoken[rank * 10 + suit] = true
		table.insert(taken, { rank, suit })
	end
	for suit = 1, 4 do
		for rank = 2, 14 do
			if not spoken[rank * 10 + suit] then
				table.insert(taken, { rank, suit })
			end
		end
	end
	-- cards are dealt from the end of the list
	local deck: { { number } } = {}
	for i = #taken, 1, -1 do
		table.insert(deck, taken[i])
	end
	return deck
end

local function rng(n: number): number
	return math.min(YOU, n)
end

-- Part 1: a fresh deal from the stacked deck, ready for saved cards to be chosen.
function Game.fresh(): GameState
	return Rules.newGame(SEATS, rng, nil, stackedDeck(), ABSENT)
end

-- Late in a game: the deck gone, a few cards each (Lesson.endgame).
function Game.endgame(): GameState
	local game = Game.fresh()
	local every: { Card } = {}
	for _, seat in ipairs(game.players) do
		for _, list in { seat.hand, seat.downs :: { any } } do
			for _, card in ipairs(list) do
				table.insert(every, card)
			end
		end
	end
	for _, card in ipairs(game.draw) do
		table.insert(every, card)
	end
	local take = dealer(every)
	local set = Lesson.endgame
	local you, them = game.players[YOU], game.players[THEM]
	you.hand, you.ups, you.downs = take(set.yourHand), take(set.yourSaved), take(set.yourDowns)
	them.hand, them.ups, them.downs = take(set.theirHand), take(set.theirSaved), take(set.theirDowns)
	you.upsChosen, them.upsChosen = true, true
	game.draw, game.pile = {}, {}
	game.phase, game.turn, game.openingRank = "play", YOU, nil
	return game
end

-- The ids of cards with these numbers in a hand, each card used once.
function Game.idsOf(hand: { Card }, ranks: { number }): { number }
	local ids: { number } = {}
	local used: { [number]: boolean } = {}
	for _, rank in ipairs(ranks) do
		for _, card in ipairs(hand) do
			if card.rank == rank and not used[card.id] then
				used[card.id] = true
				table.insert(ids, card.id)
				break
			end
		end
	end
	assert(#ids == #ranks, "the lesson asks for a card that is not in the hand")
	return ids
end

-- Makes a move by the real rules. A refusal means Lesson has a slip in it.
function Game.make(state: GameState, p: number, kind: string, payload: unknown): { GameEvent }
	local ok, outcome = Actions.apply(state, p, kind, payload)
	assert(ok == true, ("the lesson asks for a move the rules refuse (%s): %s"):format(kind, tostring(outcome)))
	return outcome :: { GameEvent }
end

-- Both players' saved cards are chosen and play begins. `yours` are the ids you chose.
function Game.save(state: GameState, yours: unknown): { GameEvent }
	local events = Game.make(state, YOU, "chooseUps", yours)
	local theirs = Game.idsOf(state.players[THEM].hand, Lesson.deal.theirSaved)
	for _, event in ipairs(Game.make(state, THEM, "chooseUps", theirs)) do
		table.insert(events, event)
	end
	local ok, began = Rules.beginPlay(state)
	assert(ok, "the lesson's game could not begin")
	for _, event in ipairs(began :: { GameEvent }) do
		table.insert(events, event)
	end
	return events
end

-- Turns the face-down card in `slot`, having first put the card the lesson wants there.
function Game.flip(state: GameState, slot: number, rank: number): { GameEvent }
	local downs = state.players[YOU].downs
	for other, card in downs do
		if typeof(card) == "table" and (card :: Card).rank == rank then
			downs[slot], downs[other] = downs[other], downs[slot]
			break
		end
	end
	return Game.make(state, YOU, "flip", slot)
end

-- The opponent's move for a "them" step.
function Game.theirs(state: GameState, step: Step): { GameEvent }
	if step.act == "pickup" then
		return Game.make(state, THEM, "pickup", nil)
	end
	return Game.make(state, THEM, "play", Game.idsOf(state.players[THEM].hand, step.ranks or {}))
end

-- Could a card of this number go on the pile now?
function Game.wouldPlay(state: GameState, rank: number): boolean
	return Rules.canPlayRank(state, rank)
end

-- Do the cards with these ids, out of `hand`, have exactly these numbers?
function Game.matches(hand: { Card }, ids: { number }, ranks: { number }): boolean
	local want: { [number]: number } = {}
	for _, rank in ipairs(ranks) do
		want[rank] = (want[rank] or 0) + 1
	end
	local count = 0
	for _, id in ipairs(ids) do
		for _, card in ipairs(hand) do
			if card.id == id then
				local left = want[card.rank] or 0
				if left == 0 then
					return false
				end
				want[card.rank] = left - 1
				count += 1
			end
		end
	end
	return count == #ranks and count == #ids
end

return Game
