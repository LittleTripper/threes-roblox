--!strict
--[[
	View — what each player is allowed to see. The server sends only these copies, so a
	client never holds another player's hand, anyone's face-down cards or the draw pile.
	Pure, no Roblox APIs.
]]

local Types = require(script.Parent.Parent.Types)
local Cards = require(script.Parent.Cards)
local Legal = require(script.Parent.Legal)

type GameState = Types.GameState
type GameEvent = Types.GameEvent
type View = Types.View
type PlayerView = Types.PlayerView

local View = {}

-- A copy of the game safe to send to player `viewer` (nil = spectator).
-- Never contains other players' hands or the draw pile, nor anyone's downs until the game
-- is over (then they are all turned up: see `revealed`).
function View.viewFor(state: GameState, viewer: number?): View
	local view: View = {
		phase = state.phase,
		turn = state.turn,
		winner = state.winner,
		openingRank = state.openingRank,
		drawCount = #state.draw,
		burnedCount = #state.burned,
		pileCount = #state.pile,
		pileTop = {},
		pile = Cards.copyCards(state.pile),
		players = {},
		you = viewer,
	}
	for i = math.max(1, #state.pile - 3), #state.pile do
		table.insert(view.pileTop, state.pile[i])
	end
	local showUps = state.phase ~= "setup"
	local over = state.phase == "over"
	for p, player in ipairs(state.players) do
		local downs: { boolean } = {}
		for slot, card in ipairs(player.downs) do
			downs[slot] = card ~= false
		end
		local entry: PlayerView = {
			handCount = #player.hand,
			ups = (showUps or p == viewer) and Cards.copyCards(player.ups) or {},
			upsChosen = player.upsChosen,
			downs = downs,
			stage = Legal.stage(state, p),
			revealed = if over then Cards.copyDowns(player.downs) else nil,
		}
		if p == viewer then
			entry.hand = Cards.copyCards(player.hand)
		end
		view.players[p] = entry
	end
	if viewer and state.phase == "play" and state.turn == viewer then
		local legal: { number } = {}
		for rank in Legal.legalRanks(state, viewer) do
			table.insert(legal, rank)
		end
		table.sort(legal)
		view.legalRanks = legal
		view.canPickUp = Legal.canPickUp(state, viewer)
		view.mustFlip = Legal.stage(state, viewer) == "down"
	end
	return view
end

-- Hide card faces a viewer shouldn't see in an event (drawn cards).
function View.redactEvent(event: GameEvent, viewer: number?): GameEvent
	if event.type == "draw" and event.player ~= viewer then
		local hidden: GameEvent =
			{ type = "draw", player = event.player, count = if event.cards then #event.cards else 0 }
		return hidden
	end
	return event
end

return View
