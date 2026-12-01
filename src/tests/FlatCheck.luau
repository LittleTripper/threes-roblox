--!strict
--[[
	FlatCheck — finds flat things lying on a floor that would flicker against each other.

		local report = require(game.ServerStorage.ThreesTests.FlatCheck:Clone())()
		print(report.clashes, report.pairs)

	Rugs, runners, mats, hearths, paving: anything level and low. Two of them clash when
	their tops are within TOO_CLOSE of each other in height and they overlap seen from
	above. ClipCheck looks for the same fault in general but treats a round rug as the
	square round it and gives up on some mixed pairs; this looks only at floors, and
	measures round against square properly.
]]

export type Report = { flats: number, clashes: number, pairs: { [string]: number } }

local LOBBY = "ThreesLobby"
local TOO_CLOSE = 0.14 -- studs between two tops (Kit.STEP is 0.15)
local LOW = 2 -- studs above the origin: only things down at floor level are looked at
local THIN = 1.2 -- a level block thicker than this is furniture, not flooring
local SLACK = 0.05 -- studs of overlap forgiven, for edges that only meet

type Flat = { part: BasePart, top: number, radius: number?, halfX: number, halfZ: number }

local function flatOf(part: BasePart): Flat?
	if not part:IsA("Part") or part.Transparency >= 1 then
		return nil
	end
	local cf, size = part.CFrame, part.Size
	local flat: Flat =
		{ part = part, top = part.Position.Y + size.Y / 2, radius = nil, halfX = size.X / 2, halfZ = size.Z / 2 }
	if part.Shape == Enum.PartType.Cylinder and math.abs(cf.RightVector.Y) > 0.99 then
		flat.top, flat.radius = part.Position.Y + size.X / 2, size.Y / 2
		return flat
	elseif part.Shape == Enum.PartType.Block and math.abs(cf.UpVector.Y) > 0.99 and size.Y <= THIN then
		-- a level block turned a quarter swaps its width and depth; other turns are not flooring here
		if math.abs(cf.RightVector.X) > 0.99 then
			return flat
		elseif math.abs(cf.RightVector.Z) > 0.99 then
			flat.halfX, flat.halfZ = size.Z / 2, size.X / 2
			return flat
		end
	end
	return nil
end

local function overlap(a: Flat, b: Flat): boolean
	local dx = math.abs(a.part.Position.X - b.part.Position.X)
	local dz = math.abs(a.part.Position.Z - b.part.Position.Z)
	local ra, rb = a.radius, b.radius
	if ra and rb then
		return math.sqrt(dx * dx + dz * dz) < ra + rb - SLACK
	elseif ra or rb then
		local round, square = if ra then a else b, if ra then b else a
		local nx, nz = math.max(dx - square.halfX, 0), math.max(dz - square.halfZ, 0)
		return math.sqrt(nx * nx + nz * nz) < (round.radius :: number) - SLACK
	end
	return dx < a.halfX + b.halfX - SLACK and dz < a.halfZ + b.halfZ - SLACK
end

-- Two lengths of the same board meeting in a corner (skirting, a rail): the same wood at
-- the same height, lapped where they meet. Known and left: see the build notes.
local function sameRun(a: Flat, b: Flat): boolean
	return a.part.Name == b.part.Name and a.part.Parent == b.part.Parent and a.part.Color == b.part.Color
end

local function label(part: BasePart): string
	local parent = part.Parent
	return (if parent then parent.Name else "?") .. "." .. part.Name
end

return function(): Report
	local lobby = workspace:FindFirstChild(LOBBY)
	assert(lobby, "build the lobby first")
	local flats: { Flat } = {}
	for _, item in ipairs(lobby:GetDescendants()) do
		local flat = if item:IsA("BasePart") then flatOf(item) else nil
		if flat and flat.top < LOW then
			table.insert(flats, flat)
		end
	end
	local pairs: { [string]: number } = {}
	local clashes = 0
	for i = 1, #flats do
		if i % 40 == 0 then
			task.wait()
		end
		for j = i + 1, #flats do
			local a, b = flats[i], flats[j]
			if math.abs(a.top - b.top) < TOO_CLOSE and not sameRun(a, b) and overlap(a, b) then
				clashes += 1
				local key = label(a.part) .. " ~ " .. label(b.part)
				pairs[key] = (pairs[key] or 0) + 1
			end
		end
	end
	return { flats = #flats, clashes = clashes, pairs = pairs }
end
