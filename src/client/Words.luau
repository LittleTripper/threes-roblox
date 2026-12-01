--!strict
--[[
	Words — every word the table says, in one place.

	The caption and tip at the bottom of the screen, what the pile needs, and the
	one-line lesson that goes with each rule the first time it comes up. Nothing here
	touches the screen: Hud shows what these return. Change wording here only.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Rules = require(shared:WaitForChild("ThreesRules"))
local Types = require(shared:WaitForChild("Types"))

type View = Types.View
type GameEvent = Types.GameEvent

local CONFIG = Rules.DEFAULT_CONFIG

local TIPS_FOR_PLAYS = 12 -- how many of your plays still get a tip about what the pile needs
local CONTROL_TIP_PLAYS = 2 -- and how many get the tip about how to play at all

local Words = {}

-- A rank with its article: "a 7", "an 8", "an A".
local function aRank(rank: number): string
	local name = Rules.RANK_NAMES[rank]
	return (if rank == 8 or rank == 14 then "an " else "a ") .. name
end

local ALWAYS = (" %s or %s always works."):format(
	string.upper(string.sub(aRank(CONFIG.resetRank), 1, 1)) .. string.sub(aRank(CONFIG.resetRank), 2),
	aRank(CONFIG.burnRank)
)

-- Is this player still new enough to be told what the pile needs?
function Words.isNew(playsMade: number): boolean
	return playsMade < TIPS_FOR_PLAYS
end

-- What the pile will accept, as one short sentence. `spellOut` adds that the two special
-- cards can always be played.
function Words.pileNeeds(view: View, spellOut: boolean?): string
	if view.openingRank then
		return "Start with " .. aRank(view.openingRank) .. "."
	end
	local top = view.pileTop[#view.pileTop]
	if not top then
		return "The pile is empty. Play anything."
	elseif top.rank == CONFIG.resetRank then
		return "A 2 is on top. Play anything."
	end
	local name = Rules.RANK_NAMES[top.rank]
	local needs = if top.rank == CONFIG.lowRank
		then ("The top card is %s. Play %s or lower."):format(aRank(top.rank), aRank(top.rank))
		else ("The top card is %s. Play %s or higher."):format(aRank(top.rank), aRank(top.rank))
	if name and spellOut then
		needs ..= ALWAYS
	end
	return needs
end

-- The same in a few capitals, for the plate that hangs over the pile.
function Words.pileTag(view: View): string
	if view.openingRank then
		return "START WITH " .. string.upper(aRank(view.openingRank))
	end
	local top = view.pileTop[#view.pileTop]
	if not top or top.rank == CONFIG.resetRank then
		return "PLAY ANYTHING"
	end
	local name = Rules.RANK_NAMES[top.rank]
	return name .. (if top.rank == CONFIG.lowRank then " OR LOWER" else " OR HIGHER")
end

-- Why you are stuck and what taking the pile will do, in one or two sentences.
local function stuck(view: View): string
	local top = view.pileTop[#view.pileTop]
	local count = #view.pile
	local cards = if count == 1 then "its 1 card goes" else ("all %d of its cards go"):format(count)
	local why = "Nothing you hold can be played."
	if top and top.rank == CONFIG.lowRank then
		why = ("Nothing you hold is %s or lower."):format(aRank(top.rank))
	elseif top then
		why = ("Nothing you hold is as high as the %s."):format(Rules.RANK_NAMES[top.rank])
	end
	return ("%s Tap the pile: %s into your hand."):format(why, cards)
end

-- The big line and the small line under it for this moment of the game.
-- `names` are the seats' names; `playsMade` is how many cards you have played this sitting.
function Words.caption(view: View, names: { string }, playsMade: number): (string, string?)
	local you = view.you
	local me = you and view.players[you]
	if view.phase == "setup" then
		if me and me.upsChosen then
			return "WAIT", nil
		end
		return "PICK 3 TO SAVE", "Tap a card to move it up."
	elseif view.phase == "play" then
		if view.turn ~= you then
			return "WAIT", nil
		elseif view.mustFlip then
			return "YOUR TURN", "Tap a face-down card."
		elseif #(view.legalRanks or {}) == 0 then
			return "TAKE THE PILE", stuck(view)
		elseif playsMade < CONTROL_TIP_PLAYS then
			return "YOUR TURN", "Tap a card to pull it out. Tap it again to play it."
		end
		-- the 7 rule is always spelled out because it runs backwards
		local top = view.pileTop[#view.pileTop]
		local afterSeven = top ~= nil and top.rank == CONFIG.lowRank
		local new = Words.isNew(playsMade)
		return "YOUR TURN", if afterSeven or new then Words.pileNeeds(view, new) else nil
	end
	local winner = view.winner
	local title = if winner == you then "YOU WIN" else string.upper(names[winner or 0] or "") .. " WINS"
	return title, "Tap the deck to play again."
end

-- The lesson an event teaches, as a key (each key is shown once) and a line; nil if none.
function Words.lesson(event: GameEvent): (string?, string?)
	if event.type == "play" then
		local cards = event.cards or {}
		local rank = cards[1] and cards[1].rank
		if rank == CONFIG.burnRank then
			return "ten", "A 10 clears the pile: those cards are out of the game, and that player goes again."
		elseif rank == CONFIG.resetRank then
			return "two", "A 2 goes on any card, and the next player may play anything."
		elseif rank == CONFIG.lowRank then
			return "seven", "After a 7, the next card must be a 7 or lower. Only the next one."
		elseif #cards >= 2 then
			return "multi", "Same number? Tap the stack again to pull out another."
		end
	elseif event.type == "burn" and event.reason == "fourOfAKind" then
		return "four", "Four of a kind clears the pile too."
	elseif event.type == "flipFail" then
		return "flip", "Face-down cards are a gamble. Too low, and you take the pile."
	elseif event.type == "pickup" then
		return "pickup", "Nobody can pass. A player who cannot play takes every card in the pile into their hand."
	elseif event.type == "takeUps" then
		return "ups", "When your hand and the deck are empty, your saved cards come next, then the face-down ones."
	end
	return nil, nil
end

return Words
