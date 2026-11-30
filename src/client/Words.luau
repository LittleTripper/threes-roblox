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

local TIPS_FOR_PLAYS = 8 -- how many of your plays still get a tip about what the pile needs
local CONTROL_TIP_PLAYS = 2 -- and how many get the tip about how to play at all

local Words = {}

-- What the pile will accept, in a few lower-case words.
function Words.pileNeeds(view: View): string
	if view.openingRank then
		return "start with a " .. Rules.RANK_NAMES[view.openingRank]
	end
	local top = view.pileTop[#view.pileTop]
	if not top or top.rank == CONFIG.resetRank then
		return "play anything"
	elseif top.rank == CONFIG.lowRank then
		return "play a " .. Rules.RANK_NAMES[CONFIG.lowRank] .. " or lower"
	end
	return Rules.RANK_NAMES[top.rank] .. " or higher"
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
		return "PICK 3 TO SAVE", "tap a card to move it up"
	elseif view.phase == "play" then
		if view.turn ~= you then
			return "WAIT", nil
		elseif view.mustFlip then
			return "YOUR TURN", "tap a face-down card"
		elseif #(view.legalRanks or {}) == 0 then
			return "TAKE THE PILE", "double tap the pile"
		elseif playsMade < CONTROL_TIP_PLAYS then
			return "YOUR TURN", "tap a card to pull it out, tap it again to play"
		end
		-- the 7 rule is always spelled out because it runs backwards
		local top = view.pileTop[#view.pileTop]
		local afterSeven = top ~= nil and top.rank == CONFIG.lowRank
		return "YOUR TURN", if afterSeven or playsMade < TIPS_FOR_PLAYS then Words.pileNeeds(view) else nil
	end
	local winner = view.winner
	local title = if winner == you then "YOU WIN" else string.upper(names[winner or 0] or "") .. " WINS"
	return title, "tap the deck to play again"
end

-- The lesson an event teaches, as a key (each key is shown once) and a line; nil if none.
function Words.lesson(event: GameEvent): (string?, string?)
	if event.type == "play" then
		local cards = event.cards or {}
		local rank = cards[1] and cards[1].rank
		if rank == CONFIG.burnRank then
			return "ten", "a 10 clears the pile and that player goes again"
		elseif rank == CONFIG.resetRank then
			return "two", "a 2 goes on anything"
		elseif rank == CONFIG.lowRank then
			return "seven", "after a 7 the next card must be 7 or lower"
		elseif #cards >= 2 then
			return "multi", "same number? tap the stack again to pull out another"
		end
	elseif event.type == "burn" and event.reason == "fourOfAKind" then
		return "four", "four of a kind clears the pile too"
	elseif event.type == "flipFail" then
		return "flip", "face-down cards are a gamble: too low and you take the pile"
	elseif event.type == "pickup" then
		return "pickup", "nothing to play means taking the whole pile"
	elseif event.type == "takeUps" then
		return "ups", "hand and deck empty: the saved cards come next, then the face-down ones"
	end
	return nil, nil
end

return Words
