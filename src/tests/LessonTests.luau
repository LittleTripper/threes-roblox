--!strict
--[[
	LessonTests — plays the practice game's whole lesson through, with nothing drawn.

		local report = require(game.ServerStorage.ThreesTests.LessonTests:Clone())()
		print(report.passed, report.failed, report.failures)

	Every step in Practice/Lesson has to be a move the real rules allow, with the
	cards the lesson says will be there, and the last step has to win the game. A
	slip anywhere in the lesson's cards or wording of moves fails here, by step.
]]

export type Report = { passed: number, failed: number, failures: { string } }

local StarterPlayer = game:GetService("StarterPlayer")

local practice = StarterPlayer:WaitForChild("StarterPlayerScripts"):WaitForChild("Practice")
local Game = require(practice:WaitForChild("Game"))
local Lesson = require(practice:WaitForChild("Lesson"))

local SENTENCE_END = "[%.!?]$"
local LONGEST_WHY = 170 -- letters that fit the box the reason is shown in

return function(): Report
	local report: Report = { passed = 0, failed = 0, failures = {} }
	local function check(name: string, fn: (...any) -> ...any)
		local ok, problem = pcall(fn)
		if ok then
			report.passed += 1
		else
			report.failed += 1
			table.insert(report.failures, name .. ": " .. tostring(problem))
		end
	end

	check("every step has a title in capitals and words that end a sentence", function()
		for i, step in ipairs(Lesson.steps) do
			assert(step.title ~= "" and step.title == string.upper(step.title), "step " .. i .. " title")
			assert(string.find(step.say, SENTENCE_END) ~= nil, "step " .. i .. " does not end a sentence")
			assert((step.who == "coach") == (step.button ~= nil), "step " .. i .. ": only the coach has a button")
			local why = step.why
			if why then
				assert(string.find(why, SENTENCE_END) ~= nil, "step " .. i .. ": the reason does not end a sentence")
				assert(#why <= LONGEST_WHY, "step " .. i .. ": the reason will not fit its box")
				assert(step.button == nil, "step " .. i .. ": a reason and a button share one space")
			end
		end
	end)

	check("the whole lesson is legal, move by move, and ends with you winning", function()
		local state = nil
		for i, step in ipairs(Lesson.steps) do
			if step.part == 1 then
				state = Game.fresh()
			elseif step.part == 2 then
				state = Game.endgame()
			end
			local game = state
			assert(game, "step " .. i .. " comes before any deal")
			local ok, problem = pcall(function()
				local you = game.players[Game.YOU]
				if step.who == "them" then
					assert(game.turn == Game.THEM, "it is not the opponent's turn")
					Game.theirs(game, step)
				elseif step.who == "you" then
					local ranks = step.ranks or {}
					if step.act == "save" then
						Game.save(game, Game.idsOf(you.hand, ranks))
					elseif step.act == "play" then
						assert(game.turn == Game.YOU, "it is not your turn")
						local ids = Game.idsOf(you.hand, ranks)
						assert(Game.matches(you.hand, ids, ranks), "the cards do not match")
						Game.make(game, Game.YOU, "play", ids)
					elseif step.act == "pickup" then
						assert(game.turn == Game.YOU, "it is not your turn")
						for _, card in ipairs(you.hand) do
							assert(not Game.wouldPlay(game, card.rank), "you could play a " .. card.rank .. " instead")
						end
						Game.make(game, Game.YOU, "pickup", nil)
					elseif step.act == "flip" then
						assert(game.turn == Game.YOU, "it is not your turn")
						-- whichever face-down card is tapped, the lesson's card turns up
						local slot = 0
						for s, card in you.downs do
							if typeof(card) == "table" then
								slot = math.max(slot, s)
							end
						end
						Game.flip(game, slot, ranks[1])
					end
				end
			end)
			assert(ok, ("step %d (%s): %s"):format(i, step.title, tostring(problem)))
		end
		local final = state
		assert(final and final.phase == "over" and final.winner == Game.YOU, "the lesson does not end with you winning")
	end)

	return report
end
