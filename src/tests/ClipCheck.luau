--!strict
--[[
	ClipCheck — finds faces that will flicker ("z-fight") in the built map.

		local report = require(game.ServerStorage.ThreesTests.ClipCheck:Clone())()
		print(report.clashes, report.groups)

	Run from the Studio command bar after rebuilding the map. Two faces flicker when they
	look the same way, lie on (nearly) the same plane, overlap, and look different (two
	parts of the same textured material count as different: their grain does not line up). This
	walks every part of the lobby and the card tables and reports each such pair that can
	actually be seen. A clean map reports 0 clashes.

	How it decides:
	- Faces count as sharing a plane when they are closer than TOO_CLOSE (just under Kit.STEP).
	- Blocks give six faces, wedges their four flat ones, cylinders their two ends (as
	  squares, so a round rug beside a square mat can be over-reported). Balls and meshes
	  are left out.
	- A pair is dropped if everywhere the two overlap is buried inside another block or
	  cylinder, which is how the backs of windows and signs sit inside their walls.
	- `area` is the smaller face's area: a guide to how much flicker, not a measurement.
]]

export type Clash = { a: string, b: string, gap: number, area: number, at: Vector3 }
export type Report = {
	parts: number,
	clashes: number,
	groups: { { pair: string, count: number, area: number, example: Vector3 } },
	list: { Clash },
}

local TOO_CLOSE = 0.14 -- studs; Kit.STEP is 0.15
local LEAST_OVERLAP = 0.06 -- studs each way; thinner slivers are not seen
local PROBE = 0.03 -- how far in front of a face to look for something covering it
local BATCH = 250 -- faces handled between yields

type Face = {
	part: BasePart,
	normal: Vector3,
	depth: number, -- along the normal
	-- the rectangle, in the plane's own two directions: its middle and its two half-sides
	mid: Vector2,
	sideA: Vector2,
	sideB: Vector2,
}

-- Two directions lying in the plane that faces `normal`, the same two for every face with that normal.
local function planeAxes(normal: Vector3): (Vector3, Vector3)
	local reference = if math.abs(normal.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	local u = normal:Cross(reference).Unit
	return u, normal:Cross(u).Unit
end

-- Two faces on one plane show as flicker unless they look exactly alike. Plain smooth
-- parts of one colour do; anything with a grain (wood, stone, leather, metal) does not,
-- even against itself, because each part lays its texture from its own corner.
local function looksDifferent(a: BasePart, b: BasePart): boolean
	local alike = a.Color == b.Color and a.Material == b.Material and a.MaterialVariant == b.MaterialVariant
	return not (alike and a.Material == Enum.Material.SmoothPlastic)
end

-- Is the point inside this block or cylinder?
local function inside(part: BasePart, point: Vector3): boolean
	local at = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	if part:IsA("Part") and part.Shape == Enum.PartType.Cylinder then
		return math.abs(at.X) < half.X and at.Y * at.Y + at.Z * at.Z < half.Y * half.Y
	end
	return math.abs(at.X) < half.X and math.abs(at.Y) < half.Y and math.abs(at.Z) < half.Z
end

-- How far a rectangle reaches either side of its middle along `axis`.
local function reach(face: Face, axis: Vector2): number
	return math.abs(face.sideA:Dot(axis)) + math.abs(face.sideB:Dot(axis))
end

-- How deeply two rectangles in one plane overlap: 0 or less means they do not.
local function overlap(a: Face, b: Face): number
	local least = math.huge
	for _, side in { a.sideA, a.sideB, b.sideA, b.sideB } do
		if side.Magnitude > 1e-6 then
			local axis = side.Unit
			local apart = math.abs((b.mid - a.mid):Dot(axis))
			least = math.min(least, reach(a, axis) + reach(b, axis) - apart)
		end
	end
	return least
end

-- Is this point of the plane within the rectangle?
local function within(face: Face, point: Vector2): boolean
	local from = point - face.mid
	for _, side in { face.sideA, face.sideB } do
		if side.Magnitude > 1e-6 and math.abs(from:Dot(side.Unit)) > side.Magnitude then
			return false
		end
	end
	return true
end

return function(roots: { Instance }?): Report
	local searched: { Instance } = roots or {}
	if not roots then
		for _, child in ipairs(workspace:GetChildren()) do
			if child.Name == "ThreesLobby" or string.match(child.Name, "^ThreesTable%d") then
				table.insert(searched, child)
			end
		end
	end

	-- every solid-looking part, and those of them that can hide a face behind them
	local parts: { BasePart } = {}
	local covers: { BasePart } = {}
	for _, root in ipairs(searched) do
		for _, item in ipairs(root:GetDescendants()) do
			if item:IsA("BasePart") and item.Transparency < 0.95 then
				table.insert(parts, item)
				local shape = if item:IsA("Part") then item.Shape else nil
				local simple = shape == Enum.PartType.Block or shape == Enum.PartType.Cylinder
				if simple and item.Transparency < 0.05 then
					table.insert(covers, item)
				end
			end
		end
	end

	local byNormal: { [string]: { Face } } = {}
	local function addFace(part: BasePart, normal: Vector3, centre: Vector3, sideA: Vector3, sideB: Vector3)
		local key = string.format("%.2f,%.2f,%.2f", normal.X, normal.Y, normal.Z)
		local u, v = planeAxes(normal)
		local list = byNormal[key]
		if not list then
			list = {}
			byNormal[key] = list
		end
		table.insert(list, {
			part = part,
			normal = normal,
			depth = centre:Dot(normal),
			mid = Vector2.new(centre:Dot(u), centre:Dot(v)),
			sideA = Vector2.new(sideA:Dot(u), sideA:Dot(v)),
			sideB = Vector2.new(sideB:Dot(u), sideB:Dot(v)),
		})
	end

	for index, part in ipairs(parts) do
		local cf, half = part.CFrame, part.Size / 2
		local x, y, z = cf.RightVector * half.X, cf.UpVector * half.Y, -cf.LookVector * half.Z
		local at = cf.Position
		if part:IsA("WedgePart") then
			addFace(part, -cf.UpVector, at - y, x, z) -- bottom
			addFace(part, -cf.LookVector, at + z, x, y) -- tall back
			addFace(part, cf.RightVector, at + x, y, z)
			addFace(part, -cf.RightVector, at - x, y, z)
		elseif part:IsA("Part") and part.Shape == Enum.PartType.Cylinder then
			addFace(part, cf.RightVector, at + x, y, z)
			addFace(part, -cf.RightVector, at - x, y, z)
		elseif part:IsA("Part") and part.Shape == Enum.PartType.Block then
			addFace(part, cf.RightVector, at + x, y, z)
			addFace(part, -cf.RightVector, at - x, y, z)
			addFace(part, cf.UpVector, at + y, x, z)
			addFace(part, -cf.UpVector, at - y, x, z)
			addFace(part, -cf.LookVector, at + z, x, y)
			addFace(part, cf.LookVector, at - z, x, y)
		end
		if index % 400 == 0 then
			task.wait()
		end
	end

	-- A spot where both faces are and nothing else stands in front of them, or nil if
	-- every such spot is covered by another part.
	local function seenAt(a: Face, b: Face): Vector3?
		local u, v = planeAxes(a.normal)
		local depth = math.max(a.depth, b.depth) + PROBE
		local small = if a.sideA.Magnitude * a.sideB.Magnitude < b.sideA.Magnitude * b.sideB.Magnitude then a else b
		local spots = { a.mid, b.mid, (a.mid + b.mid) / 2 }
		for _, sa in { -0.7, 0.7 } do
			for _, sb in { -0.7, 0.7 } do
				table.insert(spots, small.mid + small.sideA * sa + small.sideB * sb)
			end
		end
		for _, spot in spots do
			if within(a, spot) and within(b, spot) then
				local point = u * spot.X + v * spot.Y + a.normal * depth
				local covered = false
				for _, cover in ipairs(covers) do
					if cover ~= a.part and cover ~= b.part and inside(cover, point) then
						covered = true
						break
					end
				end
				if not covered then
					return u * spot.X + v * spot.Y + a.normal * a.depth
				end
			end
		end
		return nil
	end

	local list: { Clash } = {}
	local grouped: { [string]: { pair: string, count: number, area: number, example: Vector3 } } = {}
	local handled = 0
	for _, faces in byNormal do
		table.sort(faces, function(a: Face, b: Face): boolean
			return a.depth < b.depth
		end)
		for i, a in ipairs(faces) do
			local j = i + 1
			while j <= #faces and faces[j].depth - a.depth < TOO_CLOSE do
				local b = faces[j]
				if a.part ~= b.part and looksDifferent(a.part, b.part) and overlap(a, b) > LEAST_OVERLAP then
					local at = seenAt(a, b)
					if at then
						local nameA, nameB = a.part.Name, b.part.Name
						if nameA > nameB then
							nameA, nameB = nameB, nameA
						end
						local pair = nameA .. " ~ " .. nameB
						local area = 4
							* math.min(a.sideA.Magnitude * a.sideB.Magnitude, b.sideA.Magnitude * b.sideB.Magnitude)
						table.insert(list, {
							a = a.part:GetFullName(),
							b = b.part:GetFullName(),
							gap = b.depth - a.depth,
							area = area,
							at = at,
						})
						local group = grouped[pair]
						if not group then
							group = { pair = pair, count = 0, area = 0, example = at }
							grouped[pair] = group
						end
						group.count += 1
						group.area += area
					end
				end
				j += 1
			end
			handled += 1
			if handled % BATCH == 0 then
				task.wait()
			end
		end
	end

	local groups = {}
	for _, group in grouped do
		table.insert(groups, group)
	end
	table.sort(groups, function(a, b): boolean
		return a.area > b.area
	end)
	return { parts = #parts, clashes = #list, groups = groups, list = list }
end
