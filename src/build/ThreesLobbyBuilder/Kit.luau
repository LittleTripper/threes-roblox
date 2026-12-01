--!strict
--[[
	Kit — the measurements, colours and basic pieces the club is built from.

	No two faces may share a plane unless they are the same colour and material: see
	Kit.STEP. ClipCheck (beside this module) finds any that do.

	Everything is an anchored Part. Only pieces passed `solid` can be walked into
	or cast a shadow; the rest is decoration and costs nothing in physics.

	A "wall frame" is a CFrame on a wall at floor height, looking into the room.
	Kit.place(frame, x, y, out) is the point x studs along the wall, y up and
	`out` studs into the room, so furniture is described the way you would say it:
	"two studs left of the middle, against the wall".
]]

local ServerStorage = game:GetService("ServerStorage")

local Kit = {
	HEIGHT = 16, -- ceilings indoors
	FLOOR_Y = 0.3,
	WAINSCOT = 4.6, -- height of the wood panelling

	-- The least that two faces looking the same way may be apart where one lies over the
	-- other. Any closer and they flicker ("z-fight") from across the square. Every layered
	-- piece (window in wall, rug on floor, panel on panelling) steps out by at least this.
	STEP = 0.15,

	WOOD = Color3.fromRGB(46, 34, 30),
	WOOD_DARK = Color3.fromRGB(32, 25, 23),
	PAPER = Color3.fromRGB(122, 106, 90), -- wallpaper
	PLASTER = Color3.fromRGB(58, 50, 44),
	BRASS = Color3.fromRGB(184, 146, 74),
	CREAM = Color3.fromRGB(236, 226, 204),
	GLOW = Color3.fromRGB(255, 226, 190),
	WINE = Color3.fromRGB(84, 22, 30),
	IRON = Color3.fromRGB(24, 22, 24),
	LEAF = Color3.fromRGB(52, 104, 62),
	STONE = Color3.fromRGB(96, 92, 90),
	STONE_DARK = Color3.fromRGB(58, 56, 60),
	NIGHT = Color3.fromRGB(22, 26, 40), -- an unlit window

	-- textures made for this place; they live in MaterialService
	WALLPAPER = "ThreesWallpaper",
	PARQUET = "ThreesParquet",
	CARPET = "ThreesCarpet",

	SIT_PROMPT = "SitHere", -- the name of the prompt on every lobby seat

	SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold),

	count = 0, -- parts made since the last reset
}

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- stands a cylinder on its end
local FACE_OUT = CFrame.Angles(0, math.pi, 0) -- a modelled piece's front is its +Z; a wall frame looks along -Z
local MODELLED = "ThreesKit" -- the folder in ServerStorage holding the pieces modelled in Blender
local TEXT_LIMIT = 100 -- pixels: the tallest that scaled text is drawn

function Kit.block(
	parent: Instance,
	name: string,
	size: Vector3,
	at: CFrame | Vector3,
	color: Color3,
	material: Enum.Material?,
	solid: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = if typeof(at) == "Vector3" then CFrame.new(at) else at
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = solid == true
	part.CanTouch = false
	part.CanQuery = solid == true
	part.CastShadow = solid == true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	Kit.count += 1
	return part
end

-- A ramp: full height at the back (+Z of `at`), sloping down to nothing at the front.
function Kit.wedge(
	parent: Instance,
	name: string,
	size: Vector3,
	at: CFrame,
	color: Color3,
	material: Enum.Material?
): WedgePart
	local part = Instance.new("WedgePart")
	part.Name = name
	part.Size = size
	part.CFrame = at
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = parent
	Kit.count += 1
	return part
end

function Kit.ball(
	parent: Instance,
	name: string,
	diameter: number,
	at: CFrame | Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Kit.block(parent, name, Vector3.one * diameter, at, color, material)
	part.Shape = Enum.PartType.Ball
	return part
end

-- A very small glowing or coloured thing (a bulb, a flower). A cube turned on its corner
-- reads as a dot at this size and costs a fraction of a ball's triangles; there are hundreds.
local ON_CORNER = CFrame.Angles(math.rad(45), math.rad(35), 0)

function Kit.dot(
	parent: Instance,
	name: string,
	size: number,
	at: CFrame | Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local centre = if typeof(at) == "Vector3" then CFrame.new(at) else at
	return Kit.block(parent, name, Vector3.one * size * 0.8, centre * ON_CORNER, color, material)
end

-- A cylinder standing on its end, `height` tall, centred on `at`.
function Kit.post(
	parent: Instance,
	name: string,
	diameter: number,
	height: number,
	at: CFrame | Vector3,
	color: Color3,
	material: Enum.Material?,
	solid: boolean?
): Part
	local centre = if typeof(at) == "Vector3" then CFrame.new(at) else at
	local part =
		Kit.block(parent, name, Vector3.new(height, diameter, diameter), centre * UPRIGHT, color, material, solid)
	part.Shape = Enum.PartType.Cylinder
	return part
end

-- Uses one of the place's own textures on a part.
function Kit.texture(part: Part, base: Enum.Material, variant: string): Part
	part.Material = base
	part.MaterialVariant = variant
	return part
end

function Kit.wall(at: Vector3, normal: Vector3): CFrame
	local foot = Vector3.new(at.X, Kit.FLOOR_Y, at.Z)
	return CFrame.lookAt(foot, foot + normal)
end

function Kit.place(frame: CFrame, x: number, y: number, out: number): CFrame
	return frame * CFrame.new(x, y, -out)
end

function Kit.light(parent: Instance, brightness: number, range: number, color: Color3?): PointLight
	local light = Instance.new("PointLight")
	light.Brightness = brightness
	light.Range = range
	light.Color = color or Kit.GLOW
	light.Shadows = false
	light.Parent = parent
	return light
end

-- Text painted on the side of a part that faces the room.
function Kit.paint(part: Part, text: string, color: Color3, scale: number?): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	-- Scaled text stops growing at 100 pixels tall, so a tall board is drawn coarser
	-- to let its lettering fill it.
	local fill = scale or 0.8
	gui.PixelsPerStud = math.clamp(math.floor(TEXT_LIMIT / (part.Size.Y * fill)), 10, 40)
	gui.LightInfluence = 1
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(fill, fill)
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.FontFace = Kit.SERIF
	label.Parent = gui
	return label
end

-- A piece modelled in Blender (Threes-Models/builds.blend), copied from ServerStorage.ThreesKit.
-- `at` is where its middle goes, on a wall frame; `size` stretches it. Returns nil if the
-- place has no such piece, so a builder can fall back to plain parts.
function Kit.mesh(
	parent: Instance,
	name: string,
	at: CFrame,
	size: Vector3?,
	color: Color3,
	material: Enum.Material?
): MeshPart?
	local folder = ServerStorage:FindFirstChild(MODELLED)
	local template = folder and folder:FindFirstChild(name)
	if not (template and template:IsA("MeshPart")) then
		return nil
	end
	local part = template:Clone()
	if size then
		part.Size = size
	end
	part.CFrame = at * FACE_OUT
	-- Drawn in full at any distance. Left to the engine, these small meshes are swapped for
	-- rougher ones a few paces away, and their thin edges flicker as it switches back and forth.
	part.RenderFidelity = Enum.RenderFidelity.Precise
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = parent
	Kit.count += 1
	return part
end

-- Does the place have this modelled piece?
function Kit.has(name: string): boolean
	local folder = ServerStorage:FindFirstChild(MODELLED)
	return folder ~= nil and folder:FindFirstChild(name) ~= nil
end

-- Somewhere to sit. The cushion you see is separate; this is the part that seats you.
-- Brushing against it does nothing: you sit by its prompt, which the server's LobbySeats
-- script answers.
function Kit.seat(parent: Instance, at: CFrame): Seat
	local seat = Instance.new("Seat")
	seat.Name = "Seat"
	seat.Size = Vector3.new(2, 0.2, 2)
	seat.CFrame = at
	seat.Transparency = 1
	seat.Anchored = true
	seat.CanCollide = false
	seat.CanTouch = false -- or walking past would sit you down
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = Kit.SIT_PROMPT
	prompt.ActionText = "Sit"
	prompt.ObjectText = ""
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = seat
	seat.Parent = parent
	Kit.count += 1
	return seat
end

function Kit.group(parent: Instance, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

return Kit
