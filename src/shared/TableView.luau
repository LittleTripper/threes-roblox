--!nonstrict
--[[
	TableView (client): the 3D table. It draws the cards on the table from the
	view the server sends, and animates each move: cards thrown onto the pile,
	the pile blown off the table, lightning for a 10, pick-ups, blind flips.

	It never knows anything the server didn't send: other players' hands and all
	face-down cards are blank card backs.
]]

local Debris = game:GetService("Debris")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Layout = require(script.Parent.TableLayout)
local Rules = require(script.Parent.ThreesRules)

local TableView = {}

local CONFIG = Rules.DEFAULT_CONFIG
local SUIT_SYMBOL = { "♠", "♥", "♦", "♣" }
local RED, BLACK = Color3.fromRGB(205, 45, 60), Color3.fromRGB(35, 35, 45)
local SUIT_COLOR = { BLACK, RED, RED, BLACK }
local FACE = Color3.fromRGB(252, 247, 235)
local BACK = Color3.fromRGB(84, 18, 26)
local GOLD = Color3.fromRGB(214, 172, 84)
local TEAL = Color3.fromRGB(58, 150, 150)
local ORANGE = Color3.fromRGB(214, 110, 44)
local SPECIAL = {
	[CONFIG.resetRank] = { tag = "ANY", color = TEAL },
	[CONFIG.lowRank] = { tag = "LOWER", color = TEAL },
	[CONFIG.burnRank] = { tag = "CLEAR", color = ORANGE },
}
local FACE_YAW = math.pi * 1.5 -- turns card faces so the local player reads them upright

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local origin, seatCount, you = CFrame.new(), 4, 1
local cardsFolder, fxFolder
local baseCamera = CFrame.new()
local shakeUntil, shakeAmount = 0, 0
local bots = {}
local plates = {}
local handFolder
local handCards = {} -- [card id] = { part, card, face, stroke, target, style, shakeUntil }
local hoveredId = nil
local lookGoal, look = Vector2.zero, Vector2.zero -- where your head is turned, -1..1
local lookAuto = Vector2.zero
local HAND_SCALE = 1 -- held cards are close to the camera, so they are smaller
local HAND_DISTANCE = 4.2
local handSource = nil -- where your next new cards lift off from (set when you take the pile or your saved row)
local DECK_CARD = 0.014 -- thickness of one card in the draw stack
local HAND_ROW = 5.3 -- how far from the table's centre your hand lies
-- turns a flat card so its face looks at the camera and reads upright
local HELD = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, -1, 0), Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0))
TableView.onCardTapped = nil -- function(cardId, where): where is "hand" | "staged" | "spent" | "slot"
TableView.onMissTapped = nil -- function(): a tap that hit nothing
TableView.onDownTapped = nil -- function(slot)
TableView.onDeckTapped = nil -- function()
TableView.onPileTapped = nil -- function()
TableView.wordless = true -- nothing is said in words; light and motion carry it
local turnLights = {}
local lightsFolder
local slideSound
local tableModel
local entered = false
local controls
local parts = { pile = {}, hands = {}, ups = {}, downs = {}, draw = nil }
local flashEffect
local plateGui

----------------------------------------------------------------------
-- cards
----------------------------------------------------------------------

local function textLabel(props, parent)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	for key, value in pairs(props) do
		label[key] = value
	end
	label.Parent = parent
	return label
end

local CARD_BLANK = script.Parent:WaitForChild("CardBlank")
local RANK_FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local CORNER = 0.16 -- studs; matches the rounded card mesh

-- A rounded sheet covering one side of a card.
local function roundedFace(part, side, color, pixels)
	local gui = Instance.new("SurfaceGui")
	gui.Face = side
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixels
	gui.LightInfluence = 0.85
	gui.Parent = part
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Size = UDim2.fromScale(1, 1)
	face.BackgroundColor3 = color
	face.BorderSizePixel = 0
	face.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, math.floor(CORNER * pixels + 0.5))
	corner.Parent = face
	return gui, face
end

-- card = { rank, suit } for a known card, nil for a blank back
local function newCard(card)
	local part = CARD_BLANK:Clone()
	part.Name = card and "Card" or "CardBack"
	part.Size = Layout.CARD_SIZE
	if card then
		local _, face = roundedFace(part, Enum.NormalId.Top, FACE, 80)
		local ink = SUIT_COLOR[card.suit]
		local special = SPECIAL[card.rank]
		if special then
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 6
			stroke.Color = special.color
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = face
		end
		-- printed hairline border
		local line = Instance.new("Frame")
		line.BackgroundTransparency = 1
		line.Size = UDim2.fromScale(0.88, 0.915)
		line.Position = UDim2.fromScale(0.06, 0.0425)
		line.Parent = face
		local lineCorner = Instance.new("UICorner")
		lineCorner.CornerRadius = UDim.new(0, 7)
		lineCorner.Parent = line
		local lineStroke = Instance.new("UIStroke")
		lineStroke.Thickness = 1.5
		lineStroke.Color = Color3.fromRGB(212, 198, 168)
		lineStroke.Parent = line
		local name = Rules.RANK_NAMES[card.rank]
		textLabel(
			{
				Text = name,
				TextColor3 = ink,
				FontFace = RANK_FONT,
				Size = UDim2.fromScale(0.3, 0.16),
				Position = UDim2.fromScale(0.08, 0.055),
			},
			face
		)
		textLabel(
			{
				Text = SUIT_SYMBOL[card.suit],
				TextColor3 = ink,
				Size = UDim2.fromScale(0.22, 0.11),
				Position = UDim2.fromScale(0.12, 0.21),
			},
			face
		)
		textLabel(
			{
				Text = name,
				TextColor3 = ink,
				FontFace = RANK_FONT,
				Size = UDim2.fromScale(0.8, 0.4),
				Position = UDim2.fromScale(0.1, 0.27),
			},
			face
		)
		if special then
			textLabel(
				{
					Text = SUIT_SYMBOL[card.suit],
					TextColor3 = ink,
					Size = UDim2.fromScale(0.36, 0.15),
					Position = UDim2.fromScale(0.32, 0.655),
				},
				face
			)
			local tag = textLabel({
				Text = special.tag,
				TextColor3 = BLACK,
				BackgroundTransparency = 0,
				BackgroundColor3 = special.color,
				Size = UDim2.fromScale(0.76, 0.115),
				Position = UDim2.fromScale(0.12, 0.815),
			}, face)
			local tagCorner = Instance.new("UICorner")
			tagCorner.CornerRadius = UDim.new(0, 6)
			tagCorner.Parent = tag
		else
			textLabel(
				{
					Text = SUIT_SYMBOL[card.suit],
					TextColor3 = ink,
					Size = UDim2.fromScale(0.4, 0.19),
					Position = UDim2.fromScale(0.3, 0.66),
				},
				face
			)
			textLabel(
				{
					Text = name,
					TextColor3 = ink,
					FontFace = RANK_FONT,
					Rotation = 180,
					Size = UDim2.fromScale(0.3, 0.16),
					Position = UDim2.fromScale(0.62, 0.785),
				},
				face
			)
		end
	else
		roundedFace(part, Enum.NormalId.Top, FACE, 40)
	end
	-- the back: burgundy, gold frame, a diamond with the game's 3
	local _, back = roundedFace(part, Enum.NormalId.Bottom, BACK, 40)
	local inner = Instance.new("Frame")
	inner.Size = UDim2.fromScale(0.82, 0.87)
	inner.Position = UDim2.fromScale(0.09, 0.065)
	inner.BackgroundColor3 = Color3.fromRGB(112, 26, 36)
	inner.BorderSizePixel = 0
	inner.Parent = back
	local innerCorner = Instance.new("UICorner")
	innerCorner.CornerRadius = UDim.new(0, 4)
	innerCorner.Parent = inner
	local innerStroke = Instance.new("UIStroke")
	innerStroke.Thickness = 2
	innerStroke.Color = Color3.fromRGB(196, 158, 80)
	innerStroke.Parent = inner
	local diamond = Instance.new("Frame")
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Position = UDim2.fromScale(0.5, 0.5)
	diamond.Size = UDim2.fromOffset(30, 30)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = BACK
	diamond.BorderSizePixel = 0
	diamond.Parent = back
	local diamondStroke = Instance.new("UIStroke")
	diamondStroke.Thickness = 2
	diamondStroke.Color = Color3.fromRGB(196, 158, 80)
	diamondStroke.Parent = diamond
	textLabel({
		Text = "3",
		TextColor3 = Color3.fromRGB(214, 176, 96),
		FontFace = RANK_FONT,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(24, 24),
	}, back)
	return part
end

----------------------------------------------------------------------
-- where things go
----------------------------------------------------------------------

local function seatFrame(p)
	return Layout.seatFrame(origin, p, seatCount)
end

-- A card lying on the table at (x, y, z) of `frame`, turned so the local
-- player can read it.
local function flat(frame, x, y, z, faceUp, yaw)
	local position = (frame * CFrame.new(x, y, z)).Position
	local cf = CFrame.new(position) * seatFrame(you).Rotation * CFrame.Angles(0, FACE_YAW + (yaw or 0), 0)
	if not faceUp then
		cf = cf * CFrame.Angles(0, 0, math.pi)
	end
	return cf
end

-- The newest five cards are fanned out to the right; older ones stack.
local function pilePose(i, total)
	local fanStart = math.max(1, total - 3)
	local k = math.max(0, i - fanStart)
	local yaw = math.rad(((i * 53) % 29) - 14)
	return flat(seatFrame(you), -0.6 + k * 0.95, 0.03 + 0.05 * i, -0.3 + (((i * 31) % 7) - 3) * 0.05, true, yaw)
end

local function drawPose(count)
	return flat(seatFrame(you), -2.75, math.max(0.05, DECK_CARD * count) / 2, -0.3, false, 0)
end

local function slotPose(p, slot, faceUp)
	-- Cards always face the local player, so a side seat's row runs along the
	-- cards' long side and needs wider spacing to keep them from overlapping.
	local sideways = 1 - math.abs(seatFrame(p).RightVector:Dot(seatFrame(you).RightVector))
	local spacing = Layout.SLOT_SPACING + 0.65 * sideways
	return flat(
		seatFrame(p),
		(slot - 2) * spacing + (faceUp and 0.1 or 0),
		faceUp and 0.09 or 0.03,
		p == you and Layout.SLOT_RADIUS - 2.4 or Layout.SLOT_RADIUS,
		faceUp,
		faceUp and math.rad(((slot * 7) % 9) - 4) or 0
	)
end

local OPPONENT_CARD = 0.55 -- other players' held cards are smaller than table cards
local OPPONENT_HAND = Vector3.new(0, 0.78, 7.0)

local function handPose(p, i, count)
	local shown = math.min(count, 12)
	local spread = math.min(0.42, 2.7 / shown)
	local x = (i - (shown + 1) / 2) * spread
	return seatFrame(p)
		* CFrame.new(x, OPPONENT_HAND.Y - math.abs(x) * 0.08, OPPONENT_HAND.Z + math.abs(x) * 0.1 + i * 0.006)
		* CFrame.Angles(math.rad(74), 0, 0)
		* CFrame.Angles(0, math.rad(-x * 13), 0)
		* CFrame.Angles(0, math.pi / 2, 0)
end

-- Where cards come from / go to for a player's hand.
local function handCenter(p)
	if p == you then
		return flat(seatFrame(you), 0, 0.3, 5.6, true, 0)
	end
	return seatFrame(p)
		* CFrame.new(OPPONENT_HAND)
		* CFrame.Angles(math.rad(74), 0, 0)
		* CFrame.Angles(0, math.pi / 2, 0)
end

----------------------------------------------------------------------
-- motion
----------------------------------------------------------------------

local function fly(part, target, seconds, arc, onDone, spin)
	local start = part.CFrame
	local startTime = os.clock()
	spin = spin or 0
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if not part.Parent then
			connection:Disconnect()
			return
		end
		local a = math.clamp((os.clock() - startTime) / seconds, 0, 1)
		local eased = 1 - (1 - a) ^ 3
		local air = 4 * a * (1 - a)
		local travel = eased
		if spin ~= 0 then
			-- a thrown card slides a touch past its spot and settles back
			local b = a - 1
			travel = 1 + 2.4 * b ^ 3 + 1.4 * b ^ 2
		end
		local cf = start:Lerp(target, travel) + Vector3.new(0, arc * air, 0)
		if spin ~= 0 then
			cf = cf * CFrame.Angles(0, spin * (1 - eased), 0) * CFrame.Angles(air * 0.35, 0, 0)
		end
		part.CFrame = cf
		if a >= 1 then
			connection:Disconnect()
			if onDone then
				onDone()
			end
		end
	end)
end

local function destroyer(part)
	return function()
		part:Destroy()
	end
end

----------------------------------------------------------------------
-- the cards in your hand, held in front of you
----------------------------------------------------------------------

-- Your hand lies face-up on the table in front of you, in a shallow arc along
-- the table's edge. A selected card lifts and tips up toward you.
local SPRING_STEP = 1 / 240 -- longest slice the hand springs are integrated over
local HAND_ARC_SMALL = 1.3 -- radians the row of stacks may span with a few numbers in hand
local HAND_ARC_LARGE = 1.75 -- and with many
local HAND_STEP_MAX = 0.37
local STACK_SIDE = 0.52 -- each further card of a number sits this far right of the one below,
local STACK_BACK = 0.04 -- and a touch up the table, so every corner number shows and you can count them
local STAGE_SPACING = 1.95 -- pulled-out cards stand side by side, never overlapping
local STAGE_HEIGHT = 1.15
local STAGE_ROW = HAND_ROW - 1.55
local STAGE_TILT = math.rad(38)
local TOUCH_MARGIN = 0.18 -- studs of forgiveness around every tap target

-- Your hand is laid out as one small stack per card number, lowest to highest, in an
-- arc along your edge of the table. Each entry is told its stack (`group` of
-- `groupCount`) and its place in that stack (`depth`, 1 at the bottom).
local function stackPose(entry)
	local groups = entry.groupCount
	local arc = groups > 6 and HAND_ARC_LARGE or HAND_ARC_SMALL
	local step = math.min(HAND_STEP_MAX, arc / math.max(groups - 1, 1))
	local angle = (entry.group - (groups + 1) / 2) * step
	local crooked = math.rad(((entry.card.id * 37) % 7) - 3)
	return seatFrame(you)
		* CFrame.Angles(0, angle, 0)
		* CFrame.new(
			(entry.depth - 1) * STACK_SIDE,
			0.05 + entry.index * 0.035,
			HAND_ROW - (entry.depth - 1) * STACK_BACK
		)
		* CFrame.Angles(0, FACE_YAW + crooked, 0)
end

-- A pulled-out card stands in a clear row in front of the hand, tipped up to face you.
local function stagePose(entry)
	local x = (entry.stageIndex - (entry.stageCount + 1) / 2) * STAGE_SPACING
	return seatFrame(you)
		* CFrame.new(x, STAGE_HEIGHT, STAGE_ROW)
		* CFrame.Angles(STAGE_TILT, 0, 0)
		* CFrame.Angles(0, FACE_YAW, 0)
end

-- Where a card belongs right now, before any hover or motion. Taps are judged against
-- these places, never against a card in mid-flight, so what you aim at is what you get.
local function handRest(entry)
	if entry.slotIndex then
		return slotPose(you, entry.slotIndex, true) + Vector3.new(0, 0.12, 0)
	elseif entry.stageIndex then
		return stagePose(entry)
	end
	return stackPose(entry)
end

local function handTarget(entry)
	local rest = handRest(entry)
	if hoveredId == entry.card.id and not entry.slotIndex then
		-- the card under the pointer rises a little to say "this one"
		return rest * CFrame.new(0, 0.22, 0)
	end
	return rest
end

local function applyHandStyle(entry)
	local special = SPECIAL[entry.card.rank]
	local style = entry.style
	entry.face.BackgroundColor3 = style == "dim" and Color3.fromRGB(118, 116, 110)
		or (style == "selected" and Color3.fromRGB(255, 240, 190) or FACE)
	if style == "legal" or style == "selected" then
		entry.stroke.Enabled = true
		entry.stroke.Color = GOLD
		entry.stroke.Thickness = style == "selected" and 11 or 7
	elseif special then
		entry.stroke.Enabled = true
		entry.stroke.Color = special.color
		entry.stroke.Thickness = 6
	else
		entry.stroke.Enabled = false
	end
end

-- cards: your hand in display order.  styles: [card id] = "normal" | "legal" | "selected" | "dim"
function TableView.setHand(cards, styles, mode)
	if not entered then
		return
	end
	local keep = {}
	local dealt = 0
	local chosen = 0
	for index, card in ipairs(cards) do
		keep[card.id] = true
		local entry = handCards[card.id]
		if not entry then
			local part = newCard(card)
			part.Size = Vector3.new(Layout.CARD_SIZE.X * HAND_SCALE, 0.02, Layout.CARD_SIZE.Z * HAND_SCALE)
			part.CanQuery = true
			part:SetAttribute("CardId", card.id)
			local face
			for _, gui in ipairs(part:GetChildren()) do
				if gui:IsA("SurfaceGui") then
					gui.PixelsPerStud = gui.PixelsPerStud / HAND_SCALE
					gui.LightInfluence = 0.3
					if gui.Face == Enum.NormalId.Top then
						face = gui:FindFirstChildOfClass("Frame")
					end
				end
			end
			local stroke = face:FindFirstChildOfClass("UIStroke")
			if not stroke then
				stroke = Instance.new("UIStroke")
				stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				stroke.Parent = face
			end
			-- new cards lift off wherever they came from: the pile or your saved row
			-- if you just took those, otherwise the deck
			if handSource then
				part.CFrame = handSource + Vector3.new(0, 0.5 + dealt * 0.04, 0)
			elseif parts.draw then
				part.CFrame = parts.draw.CFrame + Vector3.new(0, parts.draw.Size.Y / 2 + 0.5, 0)
			else
				part.CFrame = flat(seatFrame(you), -2.75, 0.8, -0.3, false, 0)
			end
			part.Parent = handFolder
			dealt += 1
			entry = {
				part = part,
				card = card,
				face = face,
				stroke = stroke,
				shakeUntil = 0,
				holdUntil = os.clock() + (dealt - 1) * math.min(0.13, 0.8 / #cards),
			}
			handCards[card.id] = entry
		end
		entry.style = styles[card.id] or "normal"
		entry.mode = mode
		entry.slotIndex = nil
		entry.stageIndex = nil
		if entry.style == "selected" then
			chosen += 1
			if mode == "setup" then
				entry.slotIndex = chosen
			else
				entry.stageIndex = chosen
			end
		end
		entry.index = index
		entry.count = #cards
		applyHandStyle(entry)
	end
	-- stacks: cards arrive sorted, so equal numbers are neighbours
	local group, depth, lastRank = 0, 0, nil
	for _, card in ipairs(cards) do
		local entry = handCards[card.id]
		if not entry.slotIndex then
			if card.rank ~= lastRank then
				group += 1
				depth = 0
				lastRank = card.rank
			end
			depth += 1
			entry.group, entry.depth = group, depth
		end
	end
	for _, card in ipairs(cards) do
		local entry = handCards[card.id]
		entry.groupCount = math.max(group, 1)
		entry.stageCount = mode == "setup" and 0 or chosen
		entry.group, entry.depth = entry.group or 1, entry.depth or 1
		entry.rest = handRest(entry)
		entry.stackRest = stackPose(entry)
		entry.target = handTarget(entry)
		entry.thrownUntil = nil
	end
	for id, entry in pairs(handCards) do
		if not keep[id] then
			entry.part:Destroy()
			handCards[id] = nil
		end
	end
	handSource = nil
end

function TableView.clearHand()
	for id, entry in pairs(handCards) do
		entry.part:Destroy()
		handCards[id] = nil
	end
	hoveredId = nil
end

function TableView.shakeCard(cardId)
	local entry = handCards[cardId]
	if entry then
		entry.shakeUntil = os.clock() + 0.3
	end
end

-- A soft blob on the felt under a hand card. It spreads and fades as the card
-- lifts, which is most of what makes a lifted card look lifted.
local function addShadow(entry)
	local shadow = Instance.new("Part")
	shadow.Name = "Shadow"
	shadow.Transparency = 1
	shadow.Anchored = true
	shadow.CanCollide = false
	shadow.CanTouch = false
	shadow.CanQuery = false
	shadow.CastShadow = false
	shadow.Size = Vector3.new(Layout.CARD_SIZE.X, 0.02, Layout.CARD_SIZE.Z)
	local gui, face = roundedFace(shadow, Enum.NormalId.Top, Color3.new(0, 0, 0), 20)
	gui.LightInfluence = 0
	face.BackgroundTransparency = 0.6
	shadow.Parent = entry.part
	entry.shadow, entry.shadowFace = shadow, face
end

local function stepHand(dt)
	dt = math.min(dt or 1 / 60, 1 / 15)
	local now = os.clock()
	local STIFFNESS, DAMPING = 420, 30 -- quick, with one small overshoot
	-- A stiff spring stepped once per frame blows up when a frame runs long, so the
	-- frame is cut into steps short enough to stay stable at any frame rate.
	local steps = math.max(1, math.ceil(dt / SPRING_STEP))
	local h = dt / steps
	local base = seatFrame(you).Position
	local tableY = base.Y + 0.02
	local halfLength = Layout.CARD_SIZE.X / 2
	for _, entry in pairs(handCards) do
		local current = entry.part.CFrame
		local position = entry.position or current.Position
		local velocity = entry.velocity or Vector3.zero
		local rotation = entry.rotation or current.Rotation
		if entry.thrownUntil and now > entry.thrownUntil then
			entry.thrownUntil = nil
			entry.target = handTarget(entry)
		end
		local goal = entry.target
		local goalPosition = goal.Position
		if now < entry.holdUntil then
			goalPosition = position
		end
		if entry.style == "selected" and entry.mode ~= "setup" then
			-- a chosen card breathes a little so it reads as held, not parked
			goalPosition += Vector3.new(0, math.sin(now * 2.4 + entry.card.id) * 0.035, 0)
		end
		local gap = Vector3.new(goalPosition.X - position.X, 0, goalPosition.Z - position.Z).Magnitude
		goalPosition += Vector3.new(0, math.min(gap * 0.32, 1.4), 0)
		for _ = 1, steps do
			velocity += ((goalPosition - position) * STIFFNESS - velocity * DAMPING) * h
			position += velocity * h
		end
		local goalRotation = goal.Rotation
		if now < entry.shakeUntil then
			goalRotation = goalRotation * CFrame.Angles(0, math.sin(now * 60) * 0.12, 0)
		end
		rotation = rotation:Lerp(goalRotation, 1 - math.exp(-22 * dt))
		entry.position, entry.velocity, entry.rotation = position, velocity, rotation
		-- a moving card tips back against its slide, and rides up so it never cuts the felt
		local slide = Vector3.new(velocity.X, 0, velocity.Z)
		local speed = slide.Magnitude
		local lean = CFrame.identity
		local rise = 0
		if speed > 0.05 then
			local amount = math.clamp(speed * 0.022, 0, (entry.count or 3) > 4 and 0.1 or 0.32)
			lean = CFrame.fromAxisAngle(Vector3.yAxis:Cross(slide.Unit), -amount)
			rise = math.sin(amount) * halfLength
		end
		entry.part.CFrame = CFrame.new(position + Vector3.new(0, rise, 0)) * lean * rotation

		if not entry.shadow then
			addShadow(entry)
		end
		local height = math.max(position.Y + rise - tableY, 0)
		local away = Vector3.new(position.X - base.X, 0, position.Z - base.Z) -- the lamp hangs over the middle
		local offset = away.Magnitude > 0.01 and away.Unit * height * 0.55 or Vector3.zero
		local right = rotation.RightVector * Vector3.new(1, 0, 1)
		if right.Magnitude > 0.01 then
			entry.shadow.CFrame =
				CFrame.fromMatrix(Vector3.new(position.X, tableY, position.Z) + offset, right.Unit, Vector3.yAxis)
		end
		local grow = 1 + height * 0.28
		entry.shadow.Size = Vector3.new(Layout.CARD_SIZE.X * grow, 0.02, Layout.CARD_SIZE.Z * grow)
		entry.shadowFace.BackgroundTransparency = math.clamp(0.5 + height * 0.42, 0.5, 0.94)
	end
end

-- Where a ray meets a card lying at `pose`, in the card's own space, or nil if it misses.
local function hitOn(pose, ray, margin)
	local normal = pose.UpVector
	local facing = ray.Direction:Dot(normal)
	if math.abs(facing) < 1e-4 then
		return nil
	end
	local distance = (pose.Position - ray.Origin):Dot(normal) / facing
	if distance <= 0 then
		return nil
	end
	local point = pose:PointToObjectSpace(ray.Origin + ray.Direction * distance)
	if
		math.abs(point.X) <= Layout.CARD_SIZE.X / 2 + margin
		and math.abs(point.Z) <= Layout.CARD_SIZE.Z / 2 + margin
	then
		return distance
	end
	return nil
end

-- What in your hand is under a screen point. Returns a card id and where it was hit:
--   "staged"  a pulled-out card
--   "hand"    a stack that still has a card to pull; the id is that card
--   "spent"   a stack whose cards are all pulled out already
--   "slot"    a card you moved to your saved row during setup
local function handCardAt(screenPosition)
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	-- pulled-out cards stand in front of everything else
	local stagedId, stagedDistance = nil, math.huge
	for id, entry in pairs(handCards) do
		if entry.stageIndex or entry.slotIndex then
			local distance = hitOn(entry.rest, ray, TOUCH_MARGIN)
			if distance and distance < stagedDistance then
				stagedId, stagedDistance = id, distance
			end
		end
	end
	if stagedId then
		return stagedId, handCards[stagedId].slotIndex and "slot" or "staged"
	end
	-- then the stacks: where they overlap, the one lying on top wins, as it looks
	local hit = nil
	for _, entry in pairs(handCards) do
		if
			not entry.slotIndex
			and (not hit or entry.index > hit.index)
			and hitOn(entry.stackRest, ray, TOUCH_MARGIN)
		then
			hit = entry
		end
	end
	if not hit then
		return nil, nil
	end
	local top = nil
	for _, entry in pairs(handCards) do
		if
			entry.group == hit.group
			and not entry.slotIndex
			and not entry.stageIndex
			and (not top or entry.depth > top.depth)
		then
			top = entry
		end
	end
	if top then
		return top.card.id, "hand"
	end
	return hit.card.id, "spent"
end

-- The deck, the pile or one of your face-down cards under a screen point.
local function tablePartAt(screenPosition)
	if not cardsFolder then
		return nil
	end
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { cardsFolder }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 60, params)
	return hit and hit.Instance or nil
end

local function retargetHand()
	for _, entry in pairs(handCards) do
		if not entry.thrownUntil then
			entry.target = handTarget(entry)
		end
	end
end

-- Starts cards toward the pile the instant you commit, before the server answers.
-- The server's reply takes over from wherever they have got to; if the play is
-- refused, they return by themselves.
function TableView.anticipate(cardIds)
	local target = pilePose(#parts.pile + 1, #parts.pile + 1) + Vector3.new(0, 0.9, 0)
	for _, cardId in ipairs(cardIds) do
		local entry = handCards[cardId]
		if entry then
			entry.target = target
			entry.thrownUntil = os.clock() + 0.7
			entry.holdUntil = 0
		end
	end
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or not entered then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	local cardId, where = handCardAt(input.Position)
	if cardId then
		if TableView.onCardTapped then
			TableView.onCardTapped(cardId, where)
		end
		return
	end
	local part = tablePartAt(input.Position)
	local slot = part and part:GetAttribute("DownSlot")
	if slot and TableView.onDownTapped then
		TableView.onDownTapped(slot)
	elseif part and part:GetAttribute("Deck") and TableView.onDeckTapped then
		TableView.onDeckTapped()
	elseif part and part:GetAttribute("Pile") and TableView.onPileTapped then
		TableView.onPileTapped()
	elseif TableView.onMissTapped then
		TableView.onMissTapped()
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if not entered or input.UserInputType ~= Enum.UserInputType.MouseMovement then
		return
	end
	local viewport = camera.ViewportSize
	lookGoal = Vector2.new(
		math.clamp(input.Position.X / viewport.X * 2 - 1, -1, 1),
		math.clamp(input.Position.Y / viewport.Y * 2 - 1, -1, 1)
	)
	local id = handCardAt(input.Position)
	if id ~= hoveredId then
		hoveredId = id
		retargetHand()
	end
end)

-- A breathing outline. Cards glow along their own rounded edge.
local function pulse(part, color)
	local info = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	local found = false
	for _, gui in ipairs(part:GetChildren()) do
		local face = gui:IsA("SurfaceGui") and gui:FindFirstChild("Face")
		if face then
			found = true
			local stroke = Instance.new("UIStroke")
			stroke.Name = "Pulse"
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = color
			stroke.Thickness = gui.PixelsPerStud * 0.09
			stroke.Parent = face
			TweenService:Create(stroke, info, { Transparency = 0.8 }):Play()
		end
	end
	local glow = Instance.new("Highlight")
	glow.FillTransparency = 1
	glow.OutlineColor = color
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = part
	TweenService:Create(glow, info, { OutlineTransparency = 0.85 }):Play()
	return glow
end

local function cardSound()
	if not slideSound then
		return
	end
	local sound = slideSound:Clone()
	sound.PlaybackSpeed = 1.5 + math.random() * 0.4
	sound.Parent = workspace
	sound:Play()
	Debris:AddItem(sound, 2)
end

-- Fan the whole pile out for a moment so you can see what is in it.
function TableView.spreadPile()
	local total = #parts.pile
	if total == 0 then
		return
	end
	local snapshot = parts.pile
	local perRow = 8
	for i, part in ipairs(snapshot) do
		local row = math.floor((i - 1) / perRow)
		local col = (i - 1) % perRow
		local inRow = math.min(perRow, total - row * perRow)
		local x = (col - (inRow - 1) / 2) * 1.45
		TweenService:Create(part, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = flat(seatFrame(you), x, 0.6 + i * 0.012, -2.4 + row * 1.9, true, 0),
		}):Play()
	end
	task.delay(2.6, function()
		if parts.pile ~= snapshot then
			return
		end
		for i, part in ipairs(snapshot) do
			if part.Parent then
				TweenService:Create(part, TweenInfo.new(0.3), { CFrame = pilePose(i, total) }):Play()
			end
		end
	end)
end

function TableView.shake(amount, seconds)
	shakeAmount = amount
	shakeUntil = os.clock() + (seconds or 0.35)
end

local function flash(color, strength)
	flashEffect.TintColor = color
	flashEffect.Brightness = strength
	TweenService:Create(flashEffect, TweenInfo.new(0.5), { Brightness = 0, TintColor = Color3.new(1, 1, 1) }):Play()
end

local function lightning(target)
	local lampPart = tableModel and tableModel:FindFirstChild("LampLight")
	if lampPart then
		for _, light in ipairs(lampPart:GetChildren()) do
			if light:IsA("Light") then
				light.Enabled = false
				task.delay(0.45, function()
					light.Enabled = true
				end)
			end
		end
	end
	for strike = 1, 2 do
		local top = (origin * CFrame.new(0, 13, 0)).Position
		local points = { top }
		local segments = 9
		for i = 1, segments - 1 do
			local a = i / segments
			local point = top:Lerp(target, a)
				+ Vector3.new(math.random(-20, 20) / 10, 0, math.random(-20, 20) / 10) * math.sin(a * math.pi) * 0.9
			table.insert(points, point)
		end
		table.insert(points, target)
		for i = 1, #points - 1 do
			local from, to = points[i], points[i + 1]
			local bolt = Instance.new("Part")
			bolt.Anchored = true
			bolt.CanCollide = false
			bolt.CanQuery = false
			bolt.CanTouch = false
			bolt.CastShadow = false
			bolt.Material = Enum.Material.Neon
			bolt.Color = Color3.fromRGB(255, 244, 150)
			bolt.Size = Vector3.new(0.22, 0.22, (to - from).Magnitude + 0.15)
			bolt.CFrame = CFrame.lookAt((from + to) / 2, to)
			bolt.Parent = fxFolder
			Debris:AddItem(bolt, 0.16)
		end
		local glow = Instance.new("Part")
		glow.Anchored = true
		glow.CanCollide = false
		glow.CanQuery = false
		glow.Transparency = 1
		glow.Size = Vector3.new(1, 1, 1)
		glow.Position = target + Vector3.new(0, 2, 0)
		glow.Parent = fxFolder
		local light = Instance.new("PointLight")
		light.Brightness = 3
		light.Range = 45
		light.Color = Color3.fromRGB(255, 240, 170)
		light.Parent = glow
		Debris:AddItem(glow, 0.2)
		if strike == 1 then
			flash(Color3.fromRGB(255, 250, 210), 0.07)
		end
		TableView.shake(0.5, 0.3)
		task.wait(0.13)
	end
end

local function shockwave(target, color)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Ball
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.25
	ring.Size = Vector3.new(1, 1, 1)
	ring.Position = target
	ring.Parent = fxFolder
	TweenService:Create(ring, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(22, 22, 22),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.6)
	flash(color, 0.1)
	TableView.shake(0.7, 0.45)
end

-- Throws every card on the pile off the table.
local function blowAwayPile()
	local center = (seatFrame(you) * CFrame.new(1, 0, -0.3)).Position
	for _, part in ipairs(parts.pile) do
		local away = part.Position - center
		away = Vector3.new(away.X, 0, away.Z)
		if away.Magnitude < 0.1 then
			away = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5)
		end
		local angle = math.random() * math.pi * 2
		local direction = (away.Unit + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 1.4).Unit
		part.Parent = fxFolder
		part.Anchored = false
		part.CanCollide = true
		part.AssemblyLinearVelocity = direction * math.random(28, 48) + Vector3.new(0, math.random(26, 44), 0)
		part.AssemblyAngularVelocity = Vector3.new(math.random(-25, 25), math.random(-25, 25), math.random(-25, 25))
		Debris:AddItem(part, 3.2)
	end
	parts.pile = {}
end

----------------------------------------------------------------------
-- the computer players
----------------------------------------------------------------------

-- A bot only exists at a seat while it is playing there.
-- The animals are a handful of anchored meshes each. Every frame each part is
-- placed from its resting spot, so a head can turn, an arm can swing and the
-- whole animal can hop without any rig.
local NECK = Vector3.new(0, 2.75, 0)
local SHOULDER = Vector3.new(-0.95, 2.3, -0.15)
local lookTargets = {} -- [seat] = world point that seat's animal looks at

local function getBot(p)
	local model = tableModel and tableModel:FindFirstChild("Bot" .. p)
	if not model then
		bots[p] = nil
		return nil
	end
	local bot = bots[p]
	if bot and bot.model == model then
		return bot
	end
	if not model.PrimaryPart then
		return nil
	end
	local rest = model:GetPivot()
	bot = {
		model = model,
		rest = rest,
		parts = {},
		yaw = 0,
		pitch = 0,
		arm = 0,
		hop = 0,
		slump = 0,
		blinkUntil = 0,
		nextBlink = os.clock() + 1 + math.random() * 4,
		seed = math.random() * 10,
	}
	for _, part in ipairs(model:GetChildren()) do
		if part:IsA("BasePart") then
			local entry = {
				part = part,
				group = part:GetAttribute("Group") or "body",
				rel = rest:ToObjectSpace(part.CFrame),
				size = part.Size,
			}
			table.insert(bot.parts, entry)
			if part.Name == "Eyes" then
				bot.eyes = entry
			elseif part.Name == "Glints" then
				bot.glints = part
			end
		end
	end
	bots[p] = bot
	return bot
end

local function stepBots(dt)
	local now = os.clock()
	for p = 1, seatCount do
		local bot = p ~= you and getBot(p)
		if bot then
			local goalYaw, goalPitch = 0, 0
			local target = lookTargets[p]
			if target then
				local at = bot.rest:PointToObjectSpace(target) - Vector3.new(0, 4, 0)
				goalYaw = math.atan2(-at.X, -at.Z)
				-- never fully turn away from you: a third of every look is toward your seat
				local me = bot.rest:PointToObjectSpace(baseCamera.Position)
				goalYaw = math.clamp(goalYaw * 0.68 + math.atan2(-me.X, -me.Z) * 0.32, -0.85, 0.85)
				goalPitch = math.clamp(math.atan2(at.Y, math.sqrt(at.X * at.X + at.Z * at.Z)), -0.45, 0.3)
			end
			local k = 1 - math.exp(-5 * dt)
			bot.yaw += (goalYaw - bot.yaw) * k
			bot.pitch += (goalPitch - bot.pitch) * k
			bot.arm = math.max(0, bot.arm - dt / 0.45)
			bot.hop = math.max(0, bot.hop - dt / 0.8)
			bot.slump = math.max(0, bot.slump - dt / 1.4)
			local sway = math.sin(now * 0.8 + bot.seed)
			local breathe = math.sin(now * 1.7 + bot.seed)
			local hop = bot.hop > 0 and math.abs(math.sin(bot.hop * math.pi * 2)) * 0.45 or 0
			local slump = math.sin(bot.slump * math.pi)
			local base = bot.rest * CFrame.new(0, hop, 0) * CFrame.Angles(math.rad(-9) * slump, 0, math.rad(1.2) * sway)
			local head = CFrame.new(NECK + Vector3.new(0, breathe * 0.025, 0))
				* CFrame.Angles(0, bot.yaw, 0)
				* CFrame.Angles(
					bot.pitch - slump * 0.4,
					0,
					math.rad(2.5) * sway + (bot.hop > 0 and math.sin(bot.hop * math.pi * 4) * 0.12 or 0)
				)
				* CFrame.new(-NECK)
			local arm = CFrame.new(SHOULDER)
				* CFrame.Angles(math.sin(bot.arm * math.pi) * math.rad(58), 0, 0)
				* CFrame.new(-SHOULDER)
			if now > bot.nextBlink then
				bot.blinkUntil = now + 0.12
				bot.nextBlink = now + 2.2 + math.random() * 4.5
			end
			local blinking = now < bot.blinkUntil
			for _, entry in ipairs(bot.parts) do
				local group = entry.group
				local cf = base
				if group == "head" then
					cf = base * head
				elseif group == "armR" then
					cf = base * arm
				end
				entry.part.CFrame = cf * entry.rel
			end
			if bot.eyes then
				bot.eyes.part.Size = blinking and bot.eyes.size * Vector3.new(1, 0.1, 1) or bot.eyes.size
			end
			if bot.glints then
				bot.glints.Transparency = blinking and 1 or 0
			end
		end
	end
end

local function gesture(p)
	local bot = getBot(p)
	if bot then
		bot.arm = 1
	end
end

-- mood: "happy" hops, "sad" slumps forward
local function emote(p, mood)
	local bot = getBot(p)
	if not bot then
		return
	end
	if mood == "happy" then
		bot.hop = 1
	else
		bot.slump = 1
	end
end

-- Where a seat's name plate sits on the screen.
local function platePoint(p)
	local world = (seatFrame(p) * CFrame.new(0, 4.25, 8.9)).Position
	local point = camera:WorldToViewportPoint(world)
	local screen = plateGui.AbsoluteSize
	return Vector2.new(math.clamp(point.X, screen.X * 0.09, screen.X * 0.91), math.max(point.Y, screen.Y * 0.07))
end

local function setPlate(p, name, info, last, highlight)
	local plate = plates[p]
	if not plate then
		return
	end
	highlight = false
	local at = platePoint(p)
	plate.back.Position = UDim2.fromOffset(at.X, at.Y)
	plate.back.Visible = name ~= ""
	plate.name.Text = name
	plate.info.Text = ""
	plate.last.Text = ""
	plate.back.BackgroundColor3 = highlight and GOLD or Color3.fromRGB(24, 30, 40)
	plate.back.BackgroundTransparency = highlight and 0.05 or 0.25
	plate.name.TextColor3 = highlight and BLACK or Color3.new(1, 1, 1)
	plate.info.TextColor3 = highlight and BLACK or Color3.fromRGB(220, 225, 235)
	plate.last.TextColor3 = highlight and BLACK or GOLD
end

-- A speech bubble over a seat; bots also hop ("happy") or slump ("sad").
function TableView.react(p, text, mood)
	if not entered or p == you then
		return
	end
	if getBot(p) then
		emote(p, mood or "happy")
	end
	if TableView.wordless then
		return
	end
	local at = platePoint(p)
	local bubble = textLabel({
		Text = text,
		TextColor3 = BLACK,
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.fromRGB(236, 228, 210),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromOffset(at.X, at.Y - plateGui.AbsoluteSize.Y * 0.105),
		Size = UDim2.fromScale(0.16, 0.07),
		ZIndex = 5,
	}, plateGui)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.4, 0)
	corner.Parent = bubble
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.12, 0)
	padding.PaddingBottom = UDim.new(0.12, 0)
	padding.PaddingLeft = UDim.new(0.06, 0)
	padding.PaddingRight = UDim.new(0.06, 0)
	padding.Parent = bubble
	Debris:AddItem(bubble, 1.9)
end

----------------------------------------------------------------------
-- sitting down at a table / getting up
----------------------------------------------------------------------

function TableView.leave()
	if not entered then
		return
	end
	entered = false
	RunService:UnbindFromRenderStep("ThreesCamera")
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
	camera.FieldOfView = 70
	cardsFolder:ClearAllChildren()
	fxFolder:ClearAllChildren()
	TableView.clearHand()
	if lightsFolder then
		lightsFolder:Destroy()
		lightsFolder = nil
	end
	turnLights = {}
	plateGui.Enabled = false
	parts = { pile = {}, hands = {}, ups = {}, downs = {}, draw = nil }
	local character = player.Character
	if character then
		for _, descendant in ipairs(character:GetDescendants()) do
			if descendant:IsA("BasePart") or descendant:IsA("Decal") then
				descendant.LocalTransparencyModifier = 0
			end
		end
	end
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	end
	if controls then
		controls:Enable()
	end
end

function TableView.isAt(model, seat)
	return entered and tableModel == model and you == seat
end

function TableView.enter(model, yourSeat)
	TableView.leave()
	tableModel = model
	you = yourSeat or 1
	seatCount = model:GetAttribute("SeatCount") or 4
	origin = model:WaitForChild("Origin").CFrame * CFrame.new(0, -0.1, 0)
	bots = {}

	if not cardsFolder or not cardsFolder.Parent then
		cardsFolder = Instance.new("Folder")
		cardsFolder.Name = "ThreesCards"
		cardsFolder.Parent = workspace
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "ThreesEffects"
		fxFolder.Parent = workspace
		handFolder = Instance.new("Folder")
		handFolder.Name = "ThreesHand"
		handFolder.Parent = workspace
		flashEffect = Instance.new("ColorCorrectionEffect")
		flashEffect.Name = "ThreesFlash"
		flashEffect.Parent = Lighting
		plateGui = Instance.new("ScreenGui")
		plateGui.Name = "ThreesNameplates"
		plateGui.IgnoreGuiInset = true
		plateGui.ResetOnSpawn = false
		plateGui.DisplayOrder = -1
		plateGui.Parent = player:WaitForChild("PlayerGui")
	end
	plateGui:ClearAllChildren()
	plateGui.Enabled = true
	plates = {}

	local frame = seatFrame(you)
	-- Seated eye level: a little above the other players' heads, not over them.
	local eye = (frame * CFrame.new(0, 4.6, 11.6)).Position
	local target = (frame * CFrame.new(0, 0.9, -2.0)).Position
	baseCamera = CFrame.lookAt(eye, target)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfViewMode = Enum.FieldOfViewMode.MaxAxis
	camera.MaxAxisFieldOfView = 92
	camera.CFrame = baseCamera

	for p = 1, seatCount do
		if p ~= you then
			local back = Instance.new("Frame")
			back.AnchorPoint = Vector2.new(0.5, 1)
			back.Size = UDim2.fromScale(0.1, 0.038)
			back.BackgroundColor3 = Color3.fromRGB(24, 30, 40)
			back.BackgroundTransparency = 0.25
			back.Parent = plateGui
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.2, 0)
			corner.Parent = back
			plates[p] = {
				back = back,
				name = textLabel(
					{
						TextColor3 = Color3.new(1, 1, 1),
						Size = UDim2.fromScale(0.9, 0.76),
						Position = UDim2.fromScale(0.05, 0.12),
					},
					back
				),
				info = textLabel(
					{
						TextColor3 = Color3.fromRGB(220, 225, 235),
						Font = Enum.Font.GothamBold,
						Size = UDim2.fromScale(0.94, 0.26),
						Position = UDim2.fromScale(0.03, 0.4),
					},
					back
				),
				last = textLabel(
					{ TextColor3 = GOLD, Size = UDim2.fromScale(0.94, 0.3), Position = UDim2.fromScale(0.03, 0.67) },
					back
				),
			}
		end
	end

	if lightsFolder then
		lightsFolder:Destroy()
	end
	lightsFolder = Instance.new("Folder")
	lightsFolder.Name = "ThreesLights"
	lightsFolder.Parent = workspace
	turnLights = {}
	for p = 1, seatCount do
		local holder = Instance.new("Part")
		holder.Size = Vector3.new(0.4, 0.4, 0.4)
		holder.Transparency = 1
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CFrame = CFrame.new((seatFrame(p) * CFrame.new(0, 8.5, p == you and 5.0 or 7.8)).Position)
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Angle = p == you and 52 or 44
		spot.Range = 24
		spot.Brightness = 0
		spot.Color = Color3.fromRGB(255, 228, 184)
		spot.Shadows = false
		spot.Parent = holder
		holder.Parent = lightsFolder
		turnLights[p] = spot
	end
	if not slideSound then
		slideSound = Instance.new("Sound")
		slideSound.Name = "ThreesCardSlide"
		slideSound.SoundId = "rbxassetid://9113578399"
		slideSound.Volume = 0.3
		slideSound.Parent = game:GetService("SoundService")
	end

	-- While seated, movement keys and the mobile jump button are off, so
	-- nobody leaves the table by accident. The Leave button is the way out.
	pcall(function()
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		end
		local module = player:WaitForChild("PlayerScripts"):FindFirstChild("PlayerModule")
		if module then
			controls = require(module):GetControls()
			controls:Disable()
		end
	end)

	entered = true
	RunService:BindToRenderStep("ThreesCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
		camera.CameraType = Enum.CameraType.Scriptable
		local viewport = camera.ViewportSize
		local aspect = viewport.X / math.max(viewport.Y, 1)
		camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
		camera.FieldOfView = math.min(66, math.deg(2 * math.atan(math.tan(math.rad(53)) / aspect)))
		local now = os.clock()
		look = look:Lerp(lookAuto + lookGoal * 0.1, 1 - math.exp(-4 * dt))
		-- on your move you lean in over your cards; otherwise you sit back at eye level
		local lean = math.clamp(look.Y, 0, 1)
		local forward = baseCamera.LookVector * Vector3.new(1, 0, 1)
		local eye = baseCamera.Position + Vector3.new(0, 1.5 * lean, 0) + forward.Unit * 1.6 * lean
		-- Tip the view down far enough that the near edge of your hand is on screen,
		-- whatever the window's shape: just inside the frame while you wait, with room
		-- to spare on your move.
		local nearEdge = (seatFrame(you) * CFrame.new(0, 0, HAND_ROW + Layout.CARD_SIZE.X / 2)).Position - eye
		local edgeDown = math.atan2(-nearEdge.Y, Vector3.new(nearEdge.X, 0, nearEdge.Z).Magnitude)
		local baseDown = -math.asin(baseCamera.LookVector.Y)
		local halfView = math.rad(camera.FieldOfView) / 2
		local margin = (0.06 + 0.2 * lean) * halfView
		local tip = math.clamp(edgeDown - halfView + margin - baseDown, 0, math.rad(50))
		local cf = CFrame.new(eye)
			* CFrame.Angles(0, -look.X * math.rad(24), 0)
			* baseCamera.Rotation
			* CFrame.Angles(-tip, 0, 0)
			* CFrame.Angles(math.sin(now * 0.9) * 0.004, math.sin(now * 0.6) * 0.005, 0)
		if now < shakeUntil then
			cf = cf * CFrame.new((math.random() - 0.5) * shakeAmount, (math.random() - 0.5) * shakeAmount, 0)
		end
		camera.CFrame = cf
		stepHand(dt)
		stepBots(dt)
		for seat, plate in pairs(plates) do
			local at = platePoint(seat)
			plate.back.Position = UDim2.fromOffset(at.X, at.Y)
		end
		-- You sit at the camera, so your own avatar would only block the view.
		local character = player.Character
		if character then
			for _, descendant in ipairs(character:GetDescendants()) do
				if descendant:IsA("BasePart") or descendant:IsA("Decal") then
					descendant.LocalTransparencyModifier = 1
				end
			end
		end
	end)
end

-- Before a game: an empty table and who is sitting where.
function TableView.showWaiting(seats)
	TableView.clearHand()
	cardsFolder:ClearAllChildren()
	parts = { pile = {}, hands = {}, ups = {}, downs = {}, draw = nil }
	local stack = newCard(nil)
	stack.Size = Vector3.new(Layout.CARD_SIZE.X, 0.9, Layout.CARD_SIZE.Z)
	stack.CFrame = flat(seatFrame(you), 0, 0.45, 0, false, 0)
	stack.CanQuery = true
	stack:SetAttribute("Deck", true)
	stack.Parent = cardsFolder
	parts.draw = stack
	if seats[you] and not seats[you].ready then
		pulse(stack, GOLD)
		TweenService:Create(stack, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			CFrame = stack.CFrame + Vector3.new(0, 0.35, 0),
		}):Play()
	end
	lookAuto = Vector2.new(0, 0.35)
	-- your own light is on while the table waits for you
	for p, spot in pairs(turnLights) do
		spot.Brightness = (p == you and seats[you] and not seats[you].ready) and 4.5 or 0
	end
	for p, seat in ipairs(seats) do
		if seat.empty then
			setPlate(p, "", "", "", false)
		else
			setPlate(p, seat.name, seat.ready and "Ready!" or "Getting ready...", "", seat.ready)
		end
	end
end

----------------------------------------------------------------------
-- showing a state
----------------------------------------------------------------------

function TableView.sync(view, names, lastMove)
	local myMove = view.phase == "setup" or (view.phase == "play" and view.turn == you)
	lookAuto = Vector2.new(0, myMove and 0.9 or 0.3)
	cardsFolder:ClearAllChildren()
	parts = { pile = {}, hands = {}, ups = {}, downs = {}, draw = nil }

	if view.drawCount > 0 then
		local stack = newCard(nil)
		stack.Size = Vector3.new(Layout.CARD_SIZE.X, DECK_CARD * view.drawCount, Layout.CARD_SIZE.Z)
		stack.CFrame = drawPose(view.drawCount)
		stack.CanQuery = true
		stack:SetAttribute("Deck", true)
		stack.Parent = cardsFolder
		parts.draw = stack
	end

	local pile = view.pile or view.pileTop
	for i, card in ipairs(pile) do
		local part = newCard(card)
		part.CFrame = pilePose(i, #pile)
		part.CanQuery = true
		part:SetAttribute("Pile", true)
		part.Parent = cardsFolder
		parts.pile[i] = part
	end

	-- nothing you can play: the pile itself asks to be taken
	if
		view.phase == "play"
		and view.turn == you
		and view.canPickUp
		and view.legalRanks
		and #view.legalRanks == 0
		and #parts.pile > 0
	then
		pulse(parts.pile[#parts.pile], ORANGE)
	end
	-- game over: the deck glows; tap it to deal again
	if view.phase == "over" then
		if not parts.draw then
			local stack = newCard(nil)
			stack.Size = Vector3.new(Layout.CARD_SIZE.X, DECK_CARD * 52, Layout.CARD_SIZE.Z)
			stack.CFrame = drawPose(52)
			stack.CanQuery = true
			stack:SetAttribute("Deck", true)
			stack.Parent = cardsFolder
			parts.draw = stack
		end
		pulse(parts.draw, GOLD)
	end

	for p, info in ipairs(view.players) do
		parts.downs[p], parts.ups[p], parts.hands[p] = {}, {}, {}
		for slot, present in ipairs(info.downs) do
			if present then
				local part = newCard(nil)
				part.CFrame = slotPose(p, slot, false)
				if p == you then
					part.CanQuery = true
					part:SetAttribute("DownSlot", slot)
					if view.phase == "play" and view.turn == you and view.mustFlip then
						pulse(part, GOLD)
					end
				end
				part.Parent = cardsFolder
				parts.downs[p][slot] = part
			end
		end
		for slot, card in ipairs(info.ups) do
			local part = newCard(card)
			part.CFrame = slotPose(p, slot, true)
			part.Parent = cardsFolder
			parts.ups[p][slot] = part
		end
		if p ~= you then
			local shown = math.min(info.handCount, 12)
			for i = 1, shown do
				local part = newCard(nil)
				part.Size = Vector3.new(Layout.CARD_SIZE.X * OPPONENT_CARD, 0.03, Layout.CARD_SIZE.Z * OPPONENT_CARD)
				for _, gui in ipairs(part:GetChildren()) do
					if gui:IsA("SurfaceGui") then
						gui.PixelsPerStud = gui.PixelsPerStud / OPPONENT_CARD
					end
				end
				part.CFrame = handPose(p, i, info.handCount)
				part.Parent = cardsFolder
				parts.hands[p][i] = part
			end
		end
		if p ~= you then
			local isTurn = view.phase == "play" and view.turn == p
			setPlate(
				p,
				names[p] or "",
				(function()
					local text = info.handCount == 1 and "1 card in hand" or (info.handCount .. " cards in hand")
					if #info.ups > 0 then
						local ranks = {}
						for _, card in ipairs(info.ups) do
							table.insert(ranks, Rules.RANK_NAMES[card.rank])
						end
						text ..= "   Up: " .. table.concat(ranks, " ")
					end
					return text
				end)(),
				(lastMove and lastMove[p]) or "",
				isTurn
			)
		end
	end
	for p = 1, seatCount do
		if view.phase == "play" and view.turn == p then
			lookTargets[p] = (seatFrame(you) * CFrame.new(0, 0.2, 0)).Position
		elseif view.phase == "play" and view.turn ~= you then
			lookTargets[p] = (seatFrame(view.turn) * CFrame.new(0, 2.2, 8.9)).Position
		elseif view.phase == "over" and view.winner and view.winner ~= you then
			lookTargets[p] = (seatFrame(view.winner) * CFrame.new(0, 2.2, 8.9)).Position
		else
			lookTargets[p] = baseCamera.Position
		end
	end
	for p, spot in pairs(turnLights) do
		local on = view.phase == "play" and view.turn == p
		if view.phase == "setup" then
			on = p == you
		elseif view.phase == "over" then
			on = view.winner == p
		end
		TweenService:Create(spot, TweenInfo.new(0.5), { Brightness = on and 5.5 or 0 }):Play()
	end
end

-- The opening deal: three face-down cards to every seat.
function TableView.deal(view)
	cardsFolder:ClearAllChildren()
	parts = { pile = {}, hands = {}, ups = {}, downs = {}, draw = nil }
	local stack = newCard(nil)
	stack.Size = Vector3.new(Layout.CARD_SIZE.X, DECK_CARD * 52, Layout.CARD_SIZE.Z)
	stack.CFrame = drawPose(52)
	stack.Parent = cardsFolder
	local top = drawPose(52) + Vector3.new(0, 1.4, 0)
	for slot = 1, 3 do
		for p = 1, #view.players do
			local part = newCard(nil)
			part.CFrame = top
			part.Parent = cardsFolder
			fly(part, slotPose(p, slot, false), 0.32, 1.6)
			task.wait(0.07)
		end
	end
	for round = 1, 3 do
		for p = 1, #view.players do
			if p ~= you then
				local part = newCard(nil)
				part.CFrame = top
				part.Parent = cardsFolder
				fly(part, handCenter(p), 0.32, 1.2, destroyer(part))
				task.wait(0.05)
			end
		end
	end
	task.wait(0.4)
end

----------------------------------------------------------------------
-- animating one event (yields until the moment is over)
----------------------------------------------------------------------

local function settlePile()
	local total = #parts.pile
	for i, part in ipairs(parts.pile) do
		if i < total then
			TweenService:Create(part, TweenInfo.new(0.2), { CFrame = pilePose(i, total) }):Play()
		end
	end
end

function TableView.pileTopPosition()
	return (seatFrame(you) * CFrame.new(1.0, 0.4, -0.3)).Position
end

function TableView.play(event)
	local p = event.player
	if event.type == "play" then
		for _, card in ipairs(event.cards) do
			local source
			if event.from == "down" then
				local old = parts.downs[p] and parts.downs[p][event.slot]
				source = old and old.CFrame or slotPose(p, event.slot, false)
				if old then
					old:Destroy()
					parts.downs[p][event.slot] = nil
				end
			elseif p == you then
				local held = handCards[card.id]
				source = held and held.part.CFrame or handCenter(you)
				if held then
					held.part:Destroy()
					handCards[card.id] = nil
				end
			else
				local old = parts.hands[p] and table.remove(parts.hands[p])
				source = old and old.CFrame or handCenter(p)
				if old then
					old:Destroy()
				end
			end
			local part = newCard(card)
			part.CFrame = source
			part.Parent = cardsFolder
			part.CanQuery = true
			part:SetAttribute("Pile", true)
			table.insert(parts.pile, part)
			settlePile()
			cardSound()
			fly(part, pilePose(#parts.pile, #parts.pile), 0.45, 2.4, function()
				TableView.shake(0.06, 0.1)
			end, (math.random() < 0.5 and -1 or 1) * (1.4 + math.random() * 1.8))
			gesture(p)
			task.wait(0.17)
		end
		task.wait(0.4)
	elseif event.type == "burn" then
		local target = TableView.pileTopPosition()
		if event.reason == "ten" then
			lightning(target)
		else
			shockwave(target, GOLD)
		end
		blowAwayPile()
	elseif event.type == "flipFail" then
		local old = parts.downs[p] and parts.downs[p][event.slot]
		local source = old and old.CFrame or slotPose(p, event.slot, false)
		if old then
			old:Destroy()
			parts.downs[p][event.slot] = nil
		end
		local part = newCard(event.card)
		part.CFrame = source
		part.Parent = cardsFolder
		gesture(p)
		-- hold it up for everyone to see, then drop it on the pile
		local show = CFrame.lookAt(TableView.pileTopPosition() + Vector3.new(0, 3.2, 0), baseCamera.Position)
			* CFrame.Angles(math.rad(-90), 0, 0)
			* CFrame.Angles(0, math.pi / 2, 0)
		fly(part, show, 0.45, 1)
		task.wait(1.1)
		table.insert(parts.pile, part)
		fly(part, pilePose(#parts.pile, #parts.pile), 0.3, 0)
		task.wait(0.35)
	elseif event.type == "pickup" then
		if p == you then
			-- your real cards lift straight off the pile (see setHand)
			handSource = flat(seatFrame(you), 0.4, 0.3, -0.3, true, 0)
			for _, part in ipairs(parts.pile) do
				part:Destroy()
			end
			parts.pile = {}
		else
			local target = handCenter(p)
			for _, part in ipairs(parts.pile) do
				fly(part, target, 0.42, 2, destroyer(part))
				task.wait(0.035)
			end
			parts.pile = {}
			task.wait(0.45)
		end
	elseif event.type == "draw" then
		local count = event.cards and #event.cards or event.count or 0
		if p == you then
			-- your own new cards slide out of the deck as themselves (see setHand)
			count = 0
		end
		for _ = 1, count do
			local part = newCard(nil)
			part.CFrame = parts.draw and parts.draw.CFrame + Vector3.new(0, parts.draw.Size.Y / 2 + 0.1, 0)
				or drawPose(1)
			part.Parent = cardsFolder
			fly(part, handCenter(p), 0.35, 1.4, destroyer(part))
			task.wait(0.1)
		end
		task.wait(0.25)
	elseif event.type == "takeUps" then
		if p == you then
			handSource = slotPose(you, 2, true)
			for _, part in pairs(parts.ups[p] or {}) do
				part:Destroy()
			end
			parts.ups[p] = {}
		else
			for _, part in pairs(parts.ups[p] or {}) do
				fly(part, handCenter(p), 0.4, 1.5, destroyer(part))
				task.wait(0.08)
			end
			parts.ups[p] = {}
			task.wait(0.4)
		end
	elseif event.type == "win" then
		shockwave(TableView.pileTopPosition(), GOLD)
		for seat = 1, seatCount do
			if getBot(seat) then
				emote(seat, seat == p and "happy" or "sad")
			end
		end
	end
end

return TableView
