--!strict
--[[
	OverlapCheck — finds things in the built map that pass through one another.

		local report = require(game.ServerStorage.ThreesTests.OverlapCheck:Clone())()
		print(report.clashes, report.groups)

	ClipCheck finds faces that flicker. This finds the other kind of clipping: a chair
	pushed into a wall, a roof cutting into the house next door, a bench sunk in the
	paving. Two visible parts of different pieces of the map clash when they share more
	than DEEPEST_JOINT studs in every direction.

	Parts of the same piece (the same parent) are left out: a window frame is meant to
	be set into its own wall. So are the joints listed in JOINTS, each of which is how
	the thing is really built. Depth is measured from the parts' outer boxes, so two
	parts turned at an angle can be over-reported; a pair is only looked at when the
	engine agrees that they touch.
]]

export type Group = { pair: string, count: number, depth: number, example: Vector3 }
export type Report = { parts: number, clashes: number, groups: { Group } }

local LOBBY = "ThreesLobby"
local DEEPEST_JOINT = 0.25 -- studs; shallower than this is a part resting in another
local BATCH = 150 -- parts handled between yields

-- Pairs that are meant to pass through each other, as "Piece.Part ~ Piece.Part" patterns.
local JOINTS = {
	"Club%.Beam ~ %a+Bay%.Post", -- ceiling beams are carried through the posts
	"Club%.Beam ~ Fireplace%.ChimneyPier",
	"Face%.Front ~ %a+%.Ceiling", -- a ceiling runs into the back of its front wall
	"%a+%.Ceiling ~ Face%.Front",
	"Fountain%.Step ~ Square%.Paving", -- the fountain's step is bedded in the paving
}

local function box(part: BasePart): (Vector3, Vector3)
	local cf, half = part.CFrame, part.Size / 2
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local reach = Vector3.new(
		math.abs(r.X) * half.X + math.abs(u.X) * half.Y + math.abs(l.X) * half.Z,
		math.abs(r.Y) * half.X + math.abs(u.Y) * half.Y + math.abs(l.Y) * half.Z,
		math.abs(r.Z) * half.X + math.abs(u.Z) * half.Y + math.abs(l.Z) * half.Z
	)
	return cf.Position - reach, cf.Position + reach
end

local function label(part: BasePart): string
	local parent = part.Parent
	return (if parent then parent.Name else "?") .. "." .. part.Name
end

local function isJoint(pair: string): boolean
	for _, pattern in JOINTS do
		if string.find(pair, "^" .. pattern) then
			return true
		end
	end
	return false
end

return function(): Report
	local lobby = workspace:FindFirstChild(LOBBY)
	assert(lobby, "build the lobby first")
	local parts: { BasePart } = {}
	for _, item in ipairs(lobby:GetDescendants()) do
		if item:IsA("BasePart") and item.Transparency < 1 then
			table.insert(parts, item)
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { lobby }

	local byPair: { [string]: Group } = {}
	local done: { [BasePart]: boolean } = {}
	local clashes = 0
	for index, part in ipairs(parts) do
		if index % BATCH == 0 then
			task.wait()
		end
		local low, high = box(part)
		for _, other in ipairs(workspace:GetPartsInPart(part, params)) do
			if other ~= part and not done[other] and other.Parent ~= part.Parent and other.Transparency < 1 then
				local otherLow, otherHigh = box(other)
				local depth = math.min(
					math.min(high.X, otherHigh.X) - math.max(low.X, otherLow.X),
					math.min(high.Y, otherHigh.Y) - math.max(low.Y, otherLow.Y),
					math.min(high.Z, otherHigh.Z) - math.max(low.Z, otherLow.Z)
				)
				local a, b = label(part), label(other)
				local pair = if a < b then a .. " ~ " .. b else b .. " ~ " .. a
				if depth > DEEPEST_JOINT and not isJoint(pair) then
					clashes += 1
					local group = byPair[pair]
					if not group then
						group = { pair = pair, count = 0, depth = 0, example = part.Position }
						byPair[pair] = group
					end
					group.count += 1
					group.depth = math.max(group.depth, depth)
				end
			end
		end
		done[part] = true
	end

	local groups: { Group } = {}
	for _, group in byPair do
		table.insert(groups, group)
	end
	table.sort(groups, function(a: Group, b: Group): boolean
		return a.depth > b.depth
	end)
	return { parts = #parts, clashes = clashes, groups = groups }
end
