--!strict
--[[
	Link — who the table screen is talking to.

	Normally that is the server: taps go up as actions, and the state of the game
	comes back. A practice game swaps in a stand-in that lives on this client and
	answers in exactly the same shape, so the table screen plays a lesson with the very
	same code as a real game.

		Link.send("play", ids)            -- to the server, or to the stand-in
		Link.onState(function(view, events, names, meta) ... end)
		Link.onRejected(function(reason) ... end)

	A stand-in takes over with Link.takeOver(handler), answers with Link.deliver and
	Link.reject, and gives the table back with Link.handBack(). While it coaches, it
	sets Link.coach to say what the player should do next; the table screen lights up
	only that.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Types = require(shared:WaitForChild("Types"))

type View = Types.View
type GameEvent = Types.GameEvent
type TableMeta = Types.TableMeta

local remotes = shared:WaitForChild("Remotes")
local Action = remotes:WaitForChild("Action") :: RemoteEvent
local State = remotes:WaitForChild("State") :: RemoteEvent
local Rejected = remotes:WaitForChild("Rejected") :: RemoteEvent

-- What a coach wants done next. Anything left out is not wanted.
export type Coach = {
	ranks: { [number]: boolean }?, -- cards of these numbers: to save, or to play
	pickup: boolean?, -- take the pile
	flip: boolean?, -- turn a face-down card
}

type StateListener = (view: View?, events: { GameEvent }?, names: { string }?, meta: TableMeta?) -> ()
type Handler = (kind: string, payload: unknown) -> ()

local Link = {}

Link.coach = nil :: Coach?

local stateListeners: { StateListener } = {}
local rejectedListeners: { (reason: string) -> () } = {}
local standIn: Handler? = nil

function Link.send(kind: string, payload: unknown?)
	local handler = standIn
	if handler then
		task.spawn(handler, kind, payload)
	else
		Action:FireServer(kind, payload)
	end
end

function Link.onState(listener: StateListener)
	table.insert(stateListeners, listener)
end

function Link.onRejected(listener: (reason: string) -> ())
	table.insert(rejectedListeners, listener)
end

-- Is a stand-in running the table (a practice game)?
function Link.isLocal(): boolean
	return standIn ~= nil
end

-- May a card of this number be touched now? Always, unless a coach wants other cards.
function Link.wants(rank: number): boolean
	local coach = Link.coach
	if not coach then
		return true
	end
	local ranks = coach.ranks
	return ranks ~= nil and ranks[rank] == true
end

----------------------------------------------------------------------
-- for a stand-in
----------------------------------------------------------------------

function Link.takeOver(handler: Handler)
	standIn = handler
end

function Link.deliver(view: View?, events: { GameEvent }?, names: { string }?, meta: TableMeta?)
	for _, listener in ipairs(stateListeners) do
		listener(view, events, names, meta)
	end
end

function Link.reject(reason: string)
	for _, listener in ipairs(rejectedListeners) do
		listener(reason)
	end
end

-- Ends the stand-in: the table screen is told it has left, and the server is asked
-- where the player really is.
function Link.handBack()
	standIn = nil
	Link.coach = nil
	Link.deliver(nil, nil, nil, { left = true })
	Action:FireServer("sync")
end

-- the server's side of things reaches the table screen only while no stand-in is running
State.OnClientEvent:Connect(function(view: View?, events: { GameEvent }?, names: { string }?, meta: TableMeta?)
	if not standIn then
		Link.deliver(view, events, names, meta)
	end
end)
Rejected.OnClientEvent:Connect(function(reason: string)
	if not standIn then
		Link.reject(reason)
	end
end)

return Link
