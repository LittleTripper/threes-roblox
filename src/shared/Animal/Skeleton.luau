--!strict
--[[
	Skeleton — where the character kit's joints are, and the sizes the game needs.

	Written by art/character_kit.py from the kit modelled in Blender
	(art/blender_character_kit.py). Do not edit by hand: change the model and run
	the script again.

	Roblox space, at the kit's own size: feet on the ground at Y = 0, facing -Z. The
	joints named R are on the -X side; the other side is their mirror image.
]]

local Skeleton = {
	neck = Vector3.new(0, 2.33, 0),
	waist = Vector3.new(0, 1.57, 0),
	shoulderR = Vector3.new(-0.82, 2.05, 0),
	elbowR = Vector3.new(-0.82, 1.56, 0),
	hipR = Vector3.new(-0.38, 1, 0),
	kneeR = Vector3.new(-0.38, 0.55, 0),
	tailRoot = Vector3.new(0, 1.15, 0.5),
	tailMidCat = Vector3.new(0, 1.28, 1.12),
	tailMidFox = Vector3.new(0, 1.18, 1.12),
	rump = 0.795, -- the bottom of the torso: what sits on a chair
	crown = 4.33, -- the top of the head, without ears
	eyes = 3.31,
	headWidth = 2.4558,
	-- the middle of each piece's box: where an import of the kit must put each part
	centres = {
		Bowtie = Vector3.new(0, 2.13, -0.5),
		EarsBear = Vector3.new(0, 4.21, 0.06),
		EarsBunny = Vector3.new(0, 4.9053, 0.1481),
		EarsCat = Vector3.new(0, 4.4033, 0.0864),
		EarsFox = Vector3.new(0, 4.5747, 0.0864),
		EarsInnerBear = Vector3.new(0, 4.18, -0.06),
		EarsInnerBunny = Vector3.new(0, 4.9953, 0.0449),
		EarsInnerCat = Vector3.new(0, 4.4525, 0.0037),
		EarsInnerFox = Vector3.new(0, 4.6193, 0.0321),
		Forearm = Vector3.new(-0.82, 1.2849, -0.04),
		Head = Vector3.new(0, 3.33, -0.4767),
		HeadBack = Vector3.new(0, 3.33, 0.3592),
		Neck = Vector3.new(0, 2.25, 0),
		Scarf = Vector3.new(0, 1.954, 0),
		Shin = Vector3.new(-0.38, 0.375, -0.14),
		TailBear = Vector3.new(0, 1.1, 0.56),
		TailBunny = Vector3.new(0, 1.1, 0.62),
		TailCat = Vector3.new(0, 1.2104, 0.8051),
		TailCatTip = Vector3.new(0, 1.6503, 1.2108),
		TailFox = Vector3.new(0, 1.18, 0.9249),
		TailFoxTip = Vector3.new(0, 1.3219, 1.2819),
		Thigh = Vector3.new(-0.38, 0.78, 0),
		Torso = Vector3.new(0, 1.57, -0.2661),
		TorsoBack = Vector3.new(0, 1.57, 0.2011),
		UpperArm = Vector3.new(-0.82, 1.8025, 0),
	},
	-- the size of each piece's box, to check an import was not squashed or stretched
	sizes = {
		Bowtie = Vector3.new(0.9, 0.4, 0.18),
		EarsBear = Vector3.new(2.6589, 0.8, 0.39),
		EarsBunny = Vector3.new(1.8759, 2.0841, 0.3531),
		EarsCat = Vector3.new(2.2016, 0.8257, 0.3966),
		EarsFox = Vector3.new(2.1289, 1.0958, 0.3648),
		EarsInnerBear = Vector3.new(2.3436, 0.46, 0.195),
		EarsInnerBunny = Vector3.new(1.6761, 1.4643, 0.2113),
		EarsInnerCat = Vector3.new(1.9691, 0.5224, 0.2446),
		EarsInnerFox = Vector3.new(1.907, 0.71, 0.258),
		Forearm = Vector3.new(0.4821, 0.8698, 0.468),
		Head = Vector3.new(2.4558, 2, 0.9534),
		HeadBack = Vector3.new(2.4558, 2, 1.1884),
		Neck = Vector3.new(0.72, 0.5, 0.72),
		Scarf = Vector3.new(1.32, 0.808, 1.32),
		Shin = Vector3.new(0.52, 0.75, 0.8),
		TailBear = Vector3.new(0.408, 0.4, 0.39),
		TailBunny = Vector3.new(0.5934, 0.6, 0.585),
		TailCat = Vector3.new(0.28, 0.3813, 0.8842),
		TailCatTip = Vector3.new(0.26, 0.9921, 0.4217),
		TailFox = Vector3.new(0.8, 0.7991, 1.1893),
		TailFoxTip = Vector3.new(0.8, 1.0648, 1.1048),
		Thigh = Vector3.new(0.5326, 1, 0.56),
		Torso = Vector3.new(1.3951, 1.55, 0.5321),
		TorsoBack = Vector3.new(1.3951, 1.55, 0.6621),
		UpperArm = Vector3.new(0.428, 0.935, 0.45),
	},
}

return table.freeze(Skeleton)
