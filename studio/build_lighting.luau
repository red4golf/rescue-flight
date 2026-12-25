-- Sets the look of the day: a warm late-afternoon sun with long crisp shadows,
-- a little haze over the sea, and a gentle colour grade. Run once in Studio's
-- Edit mode (after build_terrain.luau, which makes the clouds and sea).
-- The storm's darker look is laid over this by FlightClient while flying.

local Lighting = game:GetService("Lighting")
local terrain = workspace.Terrain

local function ensure(className, name, parent)
	local found = parent:FindFirstChild(name)
	if found and found.ClassName ~= className then
		found = nil
	end
	if not found then
		found = parent:FindFirstChildOfClass(className) or Instance.new(className)
	end
	found.Name = name
	found.Parent = parent
	return found
end

-- Sun and shadow
pcall(function()
	Lighting.LightingStyle = Enum.LightingStyle.Realistic
end)
Lighting.ClockTime = 15.6
Lighting.GeographicLatitude = 52 -- swings the sun round so shadows fall across the aprons
Lighting.Brightness = 2.7
Lighting.Ambient = Color3.fromRGB(88, 96, 112)
Lighting.OutdoorAmbient = Color3.fromRGB(132, 142, 158)
Lighting.ColorShift_Top = Color3.fromRGB(255, 232, 196)
Lighting.ColorShift_Bottom = Color3.fromRGB(190, 205, 230)
Lighting.EnvironmentDiffuseScale = 1
Lighting.EnvironmentSpecularScale = 0.7
Lighting.ExposureCompensation = 0.1
Lighting.GlobalShadows = true
Lighting.ShadowSoftness = 0.3

-- Anything solid and tall enough to matter throws a shadow: buildings, trees, tanks,
-- vans. Paint, markings and the far sea do not.
local casters = 0
local greyBox = workspace:FindFirstChild("GreyBox")
if greyBox then
	for _, part in greyBox:GetDescendants() do
		if part:IsA("BasePart") then
			local size = part.Size
			local solid = math.min(size.X, size.Y, size.Z) >= 1.5 and part.Transparency < 0.5
			local far = part:FindFirstAncestor("FarSea") ~= nil
			part.CastShadow = solid and not far
			if part.CastShadow then
				casters += 1
			end
		end
	end
end

-- Air
local atmosphere = ensure("Atmosphere", "Atmosphere", Lighting)
atmosphere.Density = 0.27
atmosphere.Offset = 0.25
atmosphere.Haze = 1.5
atmosphere.Glare = 0.4
atmosphere.Color = Color3.fromRGB(216, 222, 228)
atmosphere.Decay = Color3.fromRGB(128, 146, 172)

-- Lens
local bloom = ensure("BloomEffect", "Bloom", Lighting)
bloom.Intensity = 0.45
bloom.Size = 28
bloom.Threshold = 1.5
bloom.Enabled = true

local rays = ensure("SunRaysEffect", "SunRays", Lighting)
rays.Intensity = 0.07
rays.Spread = 0.6
rays.Enabled = true

local grade = ensure("ColorCorrectionEffect", "Grade", Lighting)
grade.Brightness = 0.02
grade.Contrast = 0.1
grade.Saturation = 0.16
grade.TintColor = Color3.fromRGB(255, 249, 240)
grade.Enabled = true

-- Sky and sea
local clouds = terrain:FindFirstChildOfClass("Clouds")
if clouds then
	clouds.Cover = 0.55
	clouds.Density = 0.7
	clouds.Color = Color3.fromRGB(255, 250, 244)
end
terrain.WaterColor = Color3.fromRGB(24, 104, 138)
terrain.WaterTransparency = 0.55
terrain.WaterReflectance = 0.45
terrain.WaterWaveSize = 0.3
terrain.WaterWaveSpeed = 12

return string.format("Lighting set: %s style, clock %.1f, %d parts casting shadows", tostring(Lighting.LightingStyle), Lighting.ClockTime, casters)
