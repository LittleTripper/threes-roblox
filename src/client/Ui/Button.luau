--!strict
--[[
	Button — the one button every screen uses: a face sitting on a darker lip.

	What it does without being asked:
	  - pointer over it:  lifts a little and lightens
	  - pressed:          pushes down onto its lip, clicks, and a ripple spreads from
	                      where it was touched (clipped to the rounded face)
	  - cannot be used:   greys out and ignores taps
	What a screen can ask of it, by changing a number it passes in:
	  - `pop`:   bump in size once (something good happened here)
	  - `deny`:  shake side to side once (that is not allowed)
	  - `hidden`: 0 is in place, 1 is dropped below and invisible; drive it with a
	             spring to make buttons arrive one after another

	Everything that moves is a spring, so a second nudge mid-movement blends in
	instead of restarting.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local packages = ReplicatedStorage:WaitForChild("Packages")
local Ripple = require(packages:WaitForChild("Ripple"))
local Vide = require(packages:WaitForChild("Vide"))

local Sfx = require(script.Parent.Sfx)
local Theme = require(script.Parent.Theme)
local watch = require(script.Parent.watch)

local create = Vide.create
local effect = Vide.effect
local source = Vide.source

local LIFT = 2 -- pixels a button rises under the pointer
local HIDDEN_DROP = 34 -- pixels below its place a hidden button waits
local RIPPLE_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RIPPLE_START_TRANSPARENCY = 0.6
local POP_IMPULSE = 2.5
local SHAKE_IMPULSE = 700

export type Props = {
	name: string | (() -> string),
	size: UDim2,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	zIndex: number?,

	text: ((() -> string) | string)?,
	font: Font?,
	textSize: number?, -- the largest the text may be; it shrinks to fit
	textColor: (() -> Color3)?,

	color: (() -> Color3)?, -- the face at rest
	radius: number?, -- corner radius in pixels
	lip: number?, -- how deep the lip is, and so how far the face travels
	outline: (() -> Color3?)?, -- a line round the face, when it returns a colour

	enabled: (() -> boolean)?,
	held: (() -> boolean)?, -- stays pressed down (a chosen tab, a chosen card)
	hidden: (() -> number)?,
	pop: (() -> number)?,
	deny: (() -> number)?,
	quiet: boolean?, -- no click sound: the screen plays its own

	-- more to draw on the face; given how see-through it should be right now
	content: ((transparency: () -> number) -> { Instance })?,
	-- where it was touched, in screen pixels (nil from a gamepad or keyboard)
	onTap: (at: Vector2?) -> (),
}

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function Button(props: Props): Frame
	local lipDepth = props.lip or 5
	local radius = UDim.new(0, props.radius or 12)
	local function restColor(): Color3
		return if props.color then props.color() else Theme.wineDeep
	end

	local hovered = source(false)
	local pressed = source(false)

	local function usable(): boolean
		return if props.enabled then props.enabled() else true
	end
	local function isHeld(): boolean
		return if props.held then props.held() else false
	end

	local depth, depthSpring = Ripple.useSpring(0, Theme.spring.press)
	local scale, scaleSpring = Ripple.useSpring(1, Theme.spring.pop)
	local shake, shakeSpring = Ripple.useSpring(0, Theme.spring.shake)
	local color, colorSpring = Ripple.useSpring(restColor(), Theme.spring.colour)

	if props.pop then
		local first = true
		watch(props.pop, function()
			if not first then
				scaleSpring:impulse(POP_IMPULSE)
			end
			first = false
		end)
	end
	if props.deny then
		local first = true
		watch(props.deny, function()
			if not first then
				shakeSpring:impulse(-SHAKE_IMPULSE)
			end
			first = false
		end)
	end

	effect(function()
		local can = usable()
		depthSpring:setGoal(
			if isHeld() then lipDepth elseif can and pressed() then lipDepth elseif can and hovered() then -LIFT else 0
		)
		local rest = restColor()
		colorSpring:setGoal(
			if not can then Theme.dim elseif hovered() or pressed() then rest:Lerp(Color3.new(1, 1, 1), 0.12) else rest
		)
	end)

	local function transparency(): number
		return if props.hidden then math.clamp(props.hidden(), 0, 1) else 0
	end

	-- Ripples are drawn inside a CanvasGroup: unlike ClipsDescendants, it clips to the
	-- rounded corners, so the circle never pokes out past them.
	local rippleClip = create("CanvasGroup")({
		Name = "RippleClip",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 1,
		create("UICorner")({ CornerRadius = radius }),
	}) :: CanvasGroup

	-- A circle that starts where the button was touched and grows to cover its far corner.
	local function ripple(screenPoint: Vector2)
		local size = rippleClip.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local point = screenPoint - rippleClip.AbsolutePosition
		local farthest = math.max(
			point.Magnitude,
			(point - Vector2.new(size.X, 0)).Magnitude,
			(point - Vector2.new(0, size.Y)).Magnitude,
			(point - size).Magnitude
		)
		local circle = Instance.new("Frame")
		circle.Name = "Ripple"
		circle.AnchorPoint = Vector2.new(0.5, 0.5)
		-- fractions of the button, so it stays right when the screen is scaled for a phone
		circle.Position = UDim2.fromScale(point.X / size.X, point.Y / size.Y)
		circle.Size = UDim2.fromScale(0, 0)
		circle.BackgroundColor3 = Theme.goldLit
		circle.BackgroundTransparency = RIPPLE_START_TRANSPARENCY
		circle.BorderSizePixel = 0
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = circle
		circle.Parent = rippleClip
		local grow = TweenService:Create(circle, RIPPLE_INFO, {
			Size = UDim2.fromScale(farthest * 2 / size.X, farthest * 2 / size.Y),
			BackgroundTransparency = 1,
		})
		grow:Play()
		-- removed on a timer: a tween only reports finishing while frames are drawn
		task.delay(RIPPLE_INFO.Time + 0.1, function()
			circle:Destroy()
		end)
	end

	local face = create("TextButton")({
		Name = "Face",
		Position = function(): UDim2
			return UDim2.fromOffset(0, LIFT + depth())
		end,
		Size = UDim2.new(1, 0, 1, -(lipDepth + LIFT)),
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = color,
		BackgroundTransparency = transparency,
		Active = usable,

		MouseEnter = function()
			hovered(true)
		end,
		MouseLeave = function()
			hovered(false)
			pressed(false)
		end,
		MouseButton1Down = function()
			pressed(true)
			if usable() and not props.quiet then
				Sfx.play("click")
			end
		end,
		MouseButton1Up = function()
			pressed(false)
		end,
		InputBegan = function(input: InputObject)
			if isPress(input) and usable() then
				ripple(Vector2.new(input.Position.X, input.Position.Y))
			end
		end,
		InputEnded = function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				pressed(false)
				hovered(false)
			end
		end,
		Activated = function(input: InputObject?)
			if usable() then
				local at: Vector2? = nil
				if input and isPress(input) then
					at = Vector2.new(input.Position.X, input.Position.Y)
				end
				props.onTap(at)
			end
		end,

		create("UICorner")({ CornerRadius = radius }),
		create("UIStroke")({
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = 2,
			Color = function(): Color3
				local line = if props.outline then props.outline() else nil
				return line or Theme.gold
			end,
			Transparency = function(): number
				local line = if props.outline then props.outline() else nil
				return if line then transparency() else 1
			end,
		}),
		rippleClip,
		if props.text ~= nil
			then create("TextLabel")({
				Name = "Label",
				Position = UDim2.fromOffset(10, 0),
				Size = UDim2.new(1, -20, 1, 0),
				ZIndex = 2,
				BackgroundTransparency = 1,
				FontFace = props.font or Theme.sans,
				TextScaled = true,
				TextWrapped = false, -- one line, shrunk to fit
				Text = props.text,
				TextColor3 = function(): Color3
					if not usable() then
						return Theme.muted
					end
					return if props.textColor then props.textColor() else Theme.cream
				end,
				TextTransparency = transparency,
				create("UITextSizeConstraint")({ MaxTextSize = props.textSize or 18, MinTextSize = 9 }),
			})
			else nil,
		if props.content then props.content(transparency) else nil,
	})

	return create("Frame")({
		Name = props.name,
		Size = props.size,
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		LayoutOrder = props.layoutOrder,
		ZIndex = props.zIndex,
		BackgroundTransparency = 1,

		create("Frame")({
			Name = "Body",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = function(): UDim2
				local drop = if props.hidden then props.hidden() * HIDDEN_DROP else 0
				return UDim2.new(0.5, shake(), 0.5, drop)
			end,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,

			create("UIScale")({ Scale = scale }),
			create("Frame")({
				Name = "Lip",
				Position = UDim2.fromOffset(0, LIFT + lipDepth),
				Size = UDim2.new(1, 0, 1, -(lipDepth + LIFT)),
				BackgroundColor3 = function(): Color3
					return color():Lerp(Theme.shadow, 0.55)
				end,
				BackgroundTransparency = transparency,
				create("UICorner")({ CornerRadius = radius }),
			}),
			face,
		}),
	}) :: Frame
end

return Button
