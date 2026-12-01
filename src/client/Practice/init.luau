--!strict
--[[
	Practice — a guided game for someone who has never played.

		Practice.run()      -- yields until the lesson is finished or left

	The player is sat at a table of their own (a copy only they can see, set apart
	from the club) opposite one house animal, who talks them through the moves in
	Lesson: what to do each turn, and why. The cards are fixed, so the lesson is the same
	every time.

	It plays on the real table screen. This module stands in for the server (see
	Link): it keeps the game with the real rules, accepts only the move the lesson
	asks for, plays the opponent's moves, and sends the table screen exactly what a
	server would. Leaving the table (the X) ends the lesson at any point.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Threes")
local Looks = require(shared:WaitForChild("Looks"))
local Rules = require(shared:WaitForChild("ThreesRules"))
local Types = require(shared:WaitForChild("Types"))
local Vide = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Vide"))

local Link = require(script.Parent.Link)
local TableView = require(script.Parent.Table)
local CoachCard = require(script.CoachCard)
local Game = require(script.Game)
local Lesson = require(script.Lesson)

type GameState = Types.GameState
type GameEvent = Types.GameEvent
type Step = Lesson.Step

local YOU, THEM, SEATS = Game.YOU, Game.THEM, Game.SEATS
local SOURCE_TABLE = "ThreesTable1" -- the table that is copied
local TABLE_NAME = "ThreesPractice"
local APART = Vector3.new(0, -400, 0) -- where the copy stands: well away from the club
local TABLE_WAIT_SECONDS = 8
local LAMP_HEIGHT = 9 -- studs over the felt
local THEIR_PAUSE = 0.7 -- seconds between the opponent finishing speaking and making its move
local LONGEST_SPEECH = 14 -- seconds: the move is made anyway if a speech somehow never ends
local AFTER_MOVE = 1.3 -- and to watch a move land before the next words
local SETTLE = 0.6
local START_ATTRIBUTE = "PracticeStep"

local Practice = {}

local player = Players.LocalPlayer
local shown = Vide.source(false)
local words = Vide.source({ title = "", say = "", step = 1, of = #Lesson.steps } :: CoachCard.Words)
local mounted = false

local running = false
local finished: BindableEvent? = nil
local state: GameState? = nil
local index = 0
local spoken = 0 -- the last step whose speech has been said in full
local token = 0 -- changes whenever the lesson moves on or ends, so late timers do nothing

----------------------------------------------------------------------
-- telling the table screen
----------------------------------------------------------------------

local NAMES = { "You", "", Lesson.OPPONENT_NAME, "" }

local function push(events: { GameEvent }?)
	local game = state
	if not game then
		return
	end
	local visible: { GameEvent } = {}
	for _, event in ipairs(events or {}) do
		table.insert(visible, Rules.redactEvent(event, YOU))
	end
	Link.deliver(Rules.viewFor(game, YOU), visible, NAMES, { tableName = TABLE_NAME, seat = YOU, waiting = false })
end

----------------------------------------------------------------------
-- the lesson
----------------------------------------------------------------------

local advance: () -> ()

local function finish()
	local event = finished
	if running and event then
		running = false
		event:Fire()
	end
end

local function theirMove(step: Step)
	push(Game.theirs(state :: GameState, step))
end

-- What the coach wants lit for this step.
local function coachFor(step: Step): Link.Coach
	local ranks: { [number]: boolean } = {}
	if step.act == "save" or step.act == "play" then
		for _, rank in ipairs(step.ranks or {}) do
			ranks[rank] = true
		end
	end
	return { ranks = ranks, pickup = step.act == "pickup", flip = step.act == "flip" }
end

function advance()
	token += 1
	local mine = token
	index += 1
	local step = Lesson.steps[index]
	if not step then
		finish()
		return
	end
	Link.coach = {} -- nothing may be touched until the words say so
	if step.part == 1 then
		state = Game.fresh()
		push()
	elseif step.part == 2 then
		state = Game.endgame()
		push()
	end
	words({
		title = step.title,
		say = step.say,
		why = step.why,
		button = step.button,
		step = index,
		of = #Lesson.steps,
	})
	if step.who == "you" then
		Link.coach = coachFor(step)
		push() -- lights the cards the coach means
	elseif step.who == "them" then
		task.spawn(function()
			-- the animal says what it is about to do, then does it
			local waited = 0
			while running and token == mine and spoken ~= index and waited < LONGEST_SPEECH do
				waited += task.wait(0.1)
			end
			task.wait(THEIR_PAUSE)
			if running and token == mine then
				theirMove(step)
				task.wait(AFTER_MOVE)
				if running and token == mine then
					advance()
				end
			end
		end)
	end
end

local function cleanIds(payload: unknown): { number }
	local ids: { number } = {}
	if typeof(payload) == "table" then
		for _, value in payload :: { unknown } do
			if typeof(value) == "number" then
				table.insert(ids, value)
			end
		end
	end
	return ids
end

-- Everything the table screen would have sent to the server comes here instead.
local function onAction(kind: string, payload: unknown)
	if kind == "leave" then
		finish()
		return
	elseif kind == "sync" or kind == "ready" or kind == "newGame" or kind == "house" then
		return
	end
	local game, step = state, Lesson.steps[index]
	if not running or not game or not step or step.who ~= "you" then
		Link.reject("Coach")
		return
	end
	local mine = token
	local hand = game.players[YOU].hand
	local events: { GameEvent }? = nil
	local ranks = step.ranks or {}
	if kind == "chooseUps" and step.act == "save" and Game.matches(hand, cleanIds(payload), ranks) then
		events = Game.save(game, payload)
	elseif kind == "play" and step.act == "play" and Game.matches(hand, cleanIds(payload), ranks) then
		events = Game.make(game, YOU, "play", payload)
	elseif kind == "pickup" and step.act == "pickup" then
		events = Game.make(game, YOU, "pickup", nil)
	elseif kind == "flip" and step.act == "flip" and typeof(payload) == "number" then
		events = Game.flip(game, payload, ranks[1])
	end
	if not events then
		Link.reject("Coach")
		return
	end
	Link.coach = {}
	push(events)
	task.wait(AFTER_MOVE)
	if running and token == mine then
		advance()
	end
end

----------------------------------------------------------------------
-- the table
----------------------------------------------------------------------

-- A copy of a club table, for this player alone, with the opponent in the far chair.
local function buildTable(): Model?
	local source = workspace:WaitForChild(SOURCE_TABLE, TABLE_WAIT_SECONDS)
	if not source or not source:IsA("Model") then
		return nil
	end
	local copy = source:Clone()
	copy.Name = TABLE_NAME
	for _, item in ipairs(copy:GetDescendants()) do
		if item:IsA("ProximityPrompt") or item:IsA("BaseScript") then
			item:Destroy()
		elseif item:IsA("Seat") then
			item.Disabled = true
		end
	end
	for p = 1, SEATS do
		local animal = copy:FindFirstChild("Bot" .. p)
		if animal then
			animal:Destroy() -- whoever happened to be sitting at the real table
		end
	end
	copy:PivotTo(copy:GetPivot() + APART)

	local portraits = ReplicatedStorage:FindFirstChild(Looks.PORTRAITS)
	local portrait = portraits and portraits:FindFirstChild(Lesson.OPPONENT)
	local chair = copy:FindFirstChild("Seat" .. THEM)
	local origin = copy:FindFirstChild("Origin")
	if portrait and portrait:IsA("Model") and chair and chair:IsA("BasePart") and origin and origin:IsA("BasePart") then
		local animal = portrait:Clone()
		animal.Name = "Bot" .. THEM
		local sat = chair.Position + Vector3.new(0, chair.Size.Y / 2, 0)
		local facing = Vector3.new(origin.Position.X, sat.Y, origin.Position.Z)
		animal:PivotTo(CFrame.lookAt(sat, facing))
		animal.Parent = copy
	end
	-- the copy stands in the dark, away from the club's lamps: it brings its own
	if origin and origin:IsA("BasePart") then
		local lamp = Instance.new("Part")
		lamp.Name = "PracticeLamp"
		lamp.Size = Vector3.one * 0.2
		lamp.Transparency = 1
		lamp.Anchored = true
		lamp.CanCollide = false
		lamp.CanTouch = false
		lamp.CanQuery = false
		lamp.CFrame = origin.CFrame * CFrame.new(0, LAMP_HEIGHT, 0)
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 226, 180)
		glow.Brightness = 2.2
		glow.Range = 34
		glow.Shadows = false
		glow.Parent = lamp
		lamp.Parent = copy
	end
	copy.Parent = workspace
	return copy
end

function Practice.isRunning(): boolean
	return running
end

function Practice.run()
	if running or player:GetAttribute("AtTable") then
		return
	end
	local built = buildTable()
	if not built then
		return
	end
	if not mounted then
		mounted = true
		Vide.mount(function()
			return CoachCard({
				shown = shown,
				words = words,
				speaker = Lesson.OPPONENT,
				speakerName = Lesson.OPPONENT_NAME,
				onTalk = function()
					TableView.react(THEM, "talk") -- the animal at the table bobs its head as it speaks
				end,
				onSpoken = function(step: number)
					spoken = step
				end,
				onButton = function()
					local step = Lesson.steps[index]
					if running and step and step.who == "coach" then
						advance()
					end
				end,
			})
		end, player:WaitForChild("PlayerGui"))
	end
	local event = Instance.new("BindableEvent")
	running, finished = true, event
	-- for trying the lesson out: a Player attribute may start it at a later step (one that
	-- only talks, or that sets the table itself)
	local from = player:GetAttribute(START_ATTRIBUTE)
	local first = if typeof(from) == "number" then Lesson.steps[from] else nil
	index = if first and (first.who == "coach" or first.part ~= nil) then (from :: number) - 1 else 0
	state = nil
	player:SetAttribute("PracticeActive", true)
	Link.takeOver(onAction)
	advance()
	shown(true)

	event.Event:Wait()
	event:Destroy()
	token += 1
	finished = nil
	shown(false)
	Link.handBack()
	task.wait(SETTLE)
	built:Destroy()
	state = nil
	player:SetAttribute("PracticeActive", nil)
end

return Practice
