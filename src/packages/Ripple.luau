--[[
	Ripple, as the game uses it: springs and tweens that plug into Vide
	(littensy/vide-ripple 0.10.2 over littensy/ripple 0.10.2).

		local value, spring = Ripple.useSpring(0, { tension = 400, friction = 18 })
]]
local RippleCore = require(script.Parent.RippleCore)

export type Animatable = RippleCore.Animatable
export type Spring<T = any> = RippleCore.Spring<T>
export type SpringOptions<T = any> = RippleCore.SpringOptions<T>
export type Tween<T = any> = RippleCore.Tween<T>
export type TweenOptions<T = any> = RippleCore.TweenOptions<T>

return require(script.Parent.VideRipple.src)
