--!strict
--[[
	watch — runs `callback` once each time `src` changes to a new value, and once at
	the start.

	Use it, not a plain Vide.effect, for one-shot reactions such as a spring impulse
	or a sound. In Studio, Vide's strict mode runs every effect twice to catch
	mistakes, which would double every pop and shake.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Vide"))

local UNSET = newproxy()

local function watch<T>(src: () -> T, callback: (T) -> ())
	local last: any = UNSET
	Vide.effect(function()
		local value = src()
		if value ~= last then
			last = value
			Vide.untrack(function()
				callback(value)
			end)
		end
	end)
end

return watch
