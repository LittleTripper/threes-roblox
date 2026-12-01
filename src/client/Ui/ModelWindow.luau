--!strict
--[[
	ModelWindow — a small 3D window showing one model, for a screen.

		local window = ModelWindow(model, Vector3.new(0.7, 4.5, -8), Vector3.new(0, 3.9, 0))
		window.Parent = someFrame

	The model is moved into the window (give it a copy). It is lit from the front and
	above, the same for every window, so pictures match each other.
]]

local FIELD_OF_VIEW = 30

return function(model: Model, from: Vector3, at: Vector3): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.ZIndex = 2
	viewport.Ambient = Color3.fromRGB(190, 180, 170)
	viewport.LightColor = Color3.fromRGB(255, 244, 226)
	viewport.LightDirection = Vector3.new(0.4, -1, 0.6)
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	camera.CFrame = CFrame.lookAt(from, at)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	model.Parent = viewport
	return viewport
end
