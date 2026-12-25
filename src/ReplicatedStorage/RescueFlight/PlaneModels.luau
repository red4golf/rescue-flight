-- What each plane looks like: a list of simple parts, and a builder that makes them.
-- In Studio this lives at ReplicatedStorage.RescueFlight.PlaneModels.
-- The plane's nose points along -Z and up is +Y. The plane's centre sits
-- Config.GroundY above a strip, so the wheels reach 2.9 below the centre.
-- The shapes follow real light aircraft of each class; they copy no one design.

local PlaneModels = {}

local white = Color3.fromRGB(236, 238, 240)
local red = Color3.fromRGB(196, 52, 48)
local cream = Color3.fromRGB(236, 229, 210)
local teal = Color3.fromRGB(34, 128, 138)
local glass = Color3.fromRGB(46, 62, 84)
local metal = Color3.fromRGB(150, 154, 160)
local tyre = Color3.fromRGB(34, 34, 38)
local panel = Color3.fromRGB(214, 206, 186)

local rad = math.rad
local function at(x, y, z)
	return CFrame.new(x, y, z)
end
-- A cylinder's axis is its X; this turns it to lie along the fuselage.
local alongZ = CFrame.Angles(0, rad(90), 0)
-- A wedge stands tall at its back with the slope facing up and forward. Upside down
-- and turned round it is a tail cone: tall at the front, flat on top, belly rising.
local tailCone = CFrame.Angles(rad(180), 0, 0)

-- Each part: Name, Kind ("Block", "Wedge", "Cylinder" or "Ball"), Size, CFrame from the
-- plane's centre, Color. Optional: Shadow (casts one), Shine (reflectance), Spin (turns
-- with the engine), Disc (the blur of a turning propeller: shown only when it turns).
PlaneModels.Shapes = {
	-- Kestrel: a high-wing four-seater on a sprung main gear, with wing struts.
	four = {
		{ Name = "Cabin", Kind = "Block", Size = Vector3.new(4.2, 4.2, 8), CFrame = at(0, 0, -1), Color = white, Shadow = true },
		{ Name = "Cowl", Kind = "Block", Size = Vector3.new(3.8, 3.4, 4.2), CFrame = at(0, -0.3, -7.1), Color = white },
		{ Name = "NoseBowl", Kind = "Cylinder", Size = Vector3.new(0.8, 3.2, 3.2), CFrame = at(0, -0.3, -9.5) * alongZ, Color = red },
		{ Name = "Spinner", Kind = "Ball", Size = Vector3.new(1.3, 1.3, 1.3), CFrame = at(0, -0.3, -10.2), Color = metal },
		{ Name = "Propeller", Kind = "Block", Size = Vector3.new(0.45, 7, 0.16), CFrame = at(0, -0.3, -10.3), Color = tyre, Spin = true },
		{ Name = "PropDisc", Kind = "Cylinder", Size = Vector3.new(0.06, 7, 7), CFrame = at(0, -0.3, -10.3) * alongZ, Color = metal, Disc = true },
		{ Name = "Windscreen", Kind = "Wedge", Size = Vector3.new(3.9, 1.7, 2.6), CFrame = at(0, 1.25, -6.3), Color = glass, Shine = 0.35 },
		{ Name = "Windows", Kind = "Block", Size = Vector3.new(4.32, 1.4, 5.6), CFrame = at(0, 1.1, -1.9), Color = glass, Shine = 0.35 },
		{ Name = "RearWindow", Kind = "Wedge", Size = Vector3.new(3.5, 1.3, 2.2), CFrame = at(0, 1.5, 4.1) * CFrame.Angles(0, rad(180), 0), Color = glass, Shine = 0.35 },
		{ Name = "Stripe", Kind = "Block", Size = Vector3.new(4.3, 0.5, 12.4), CFrame = at(0, -0.35, -3.05), Color = red },
		{ Name = "TailCone", Kind = "Wedge", Size = Vector3.new(3.4, 3.4, 10.5), CFrame = at(0, 0.4, 8.25) * tailCone, Color = white, Shadow = true },
		{ Name = "Wing", Kind = "Block", Size = Vector3.new(32, 0.5, 5.6), CFrame = at(0, 2.4, -1.6), Color = white, Shadow = true },
		{ Name = "WingTipLeft", Kind = "Block", Size = Vector3.new(1.2, 0.56, 5.6), CFrame = at(-16.6, 2.4, -1.6), Color = red },
		{ Name = "WingTipRight", Kind = "Block", Size = Vector3.new(1.2, 0.56, 5.6), CFrame = at(16.6, 2.4, -1.6), Color = red },
		{ Name = "StrutLeft", Kind = "Block", Size = Vector3.new(6.5, 0.22, 0.6), CFrame = at(-4.5, 0.25, -1.6) * CFrame.Angles(0, 0, rad(-40)), Color = metal },
		{ Name = "StrutRight", Kind = "Block", Size = Vector3.new(6.5, 0.22, 0.6), CFrame = at(4.5, 0.25, -1.6) * CFrame.Angles(0, 0, rad(40)), Color = metal },
		{ Name = "Tailplane", Kind = "Block", Size = Vector3.new(11, 0.35, 3), CFrame = at(0, 1.7, 12), Color = white, Shadow = true },
		{ Name = "Fin", Kind = "Wedge", Size = Vector3.new(0.4, 4.8, 4.6), CFrame = at(0, 4.5, 11.2), Color = red },
		{ Name = "GearSpring", Kind = "Block", Size = Vector3.new(6.6, 0.25, 0.9), CFrame = at(0, -2.05, -1), Color = metal },
		{ Name = "WheelLeft", Kind = "Cylinder", Size = Vector3.new(0.6, 1.6, 1.6), CFrame = at(-3.4, -2.1, -1), Color = tyre },
		{ Name = "WheelRight", Kind = "Cylinder", Size = Vector3.new(0.6, 1.6, 1.6), CFrame = at(3.4, -2.1, -1), Color = tyre },
		{ Name = "NoseStrut", Kind = "Block", Size = Vector3.new(0.25, 1.2, 0.25), CFrame = at(0, -1.9, -7.6), Color = metal },
		{ Name = "NoseWheel", Kind = "Cylinder", Size = Vector3.new(0.5, 1.4, 1.4), CFrame = at(0, -2.2, -7.6), Color = tyre },
	},
	-- Heron Six: a low-wing six-seater, longer and wider, with a cargo door on the left.
	six = {
		{ Name = "Cabin", Kind = "Block", Size = Vector3.new(5, 4.4, 11), CFrame = at(0, 0.2, -1), Color = cream, Shadow = true },
		{ Name = "Cowl", Kind = "Block", Size = Vector3.new(4.4, 3.6, 5), CFrame = at(0, -0.1, -9), Color = cream },
		{ Name = "NoseBowl", Kind = "Cylinder", Size = Vector3.new(0.9, 3.5, 3.5), CFrame = at(0, -0.1, -11.8) * alongZ, Color = teal },
		{ Name = "Spinner", Kind = "Ball", Size = Vector3.new(1.5, 1.5, 1.5), CFrame = at(0, -0.1, -12.6), Color = metal },
		{ Name = "Propeller", Kind = "Block", Size = Vector3.new(0.5, 7.6, 0.18), CFrame = at(0, -0.1, -12.7), Color = tyre, Spin = true },
		{ Name = "PropDisc", Kind = "Cylinder", Size = Vector3.new(0.06, 7.6, 7.6), CFrame = at(0, -0.1, -12.7) * alongZ, Color = metal, Disc = true },
		{ Name = "Windscreen", Kind = "Wedge", Size = Vector3.new(4.7, 1.9, 2.8), CFrame = at(0, 1.45, -7.9), Color = glass, Shine = 0.35 },
		{ Name = "Windows", Kind = "Block", Size = Vector3.new(5.12, 1.4, 8.6), CFrame = at(0, 1.35, -1.9), Color = glass, Shine = 0.35 },
		{ Name = "Stripe", Kind = "Block", Size = Vector3.new(5.1, 0.6, 17), CFrame = at(0, -0.15, -3), Color = teal },
		{ Name = "CargoDoor", Kind = "Block", Size = Vector3.new(0.1, 1.5, 3.2), CFrame = at(-2.5, -1.2, 2.4), Color = panel },
		{ Name = "TailCone", Kind = "Wedge", Size = Vector3.new(4.2, 3.8, 11.5), CFrame = at(0, 0.5, 10.25) * tailCone, Color = cream, Shadow = true },
		{ Name = "WingLeft", Kind = "Block", Size = Vector3.new(19.2, 0.6, 7), CFrame = at(-9.5, -0.8, -1.5) * CFrame.Angles(0, 0, rad(-5)), Color = cream, Shadow = true },
		{ Name = "WingRight", Kind = "Block", Size = Vector3.new(19.2, 0.6, 7), CFrame = at(9.5, -0.8, -1.5) * CFrame.Angles(0, 0, rad(5)), Color = cream, Shadow = true },
		{ Name = "WingTipLeft", Kind = "Block", Size = Vector3.new(1.3, 0.66, 7), CFrame = at(-19.3, 0.06, -1.5) * CFrame.Angles(0, 0, rad(-5)), Color = teal },
		{ Name = "WingTipRight", Kind = "Block", Size = Vector3.new(1.3, 0.66, 7), CFrame = at(19.3, 0.06, -1.5) * CFrame.Angles(0, 0, rad(5)), Color = teal },
		{ Name = "Tailplane", Kind = "Block", Size = Vector3.new(14, 0.4, 3.6), CFrame = at(0, 2, 14), Color = cream, Shadow = true },
		{ Name = "Fin", Kind = "Wedge", Size = Vector3.new(0.5, 5.6, 5.6), CFrame = at(0, 5.2, 13.2), Color = teal },
		{ Name = "LegLeft", Kind = "Block", Size = Vector3.new(0.3, 1.4, 0.3), CFrame = at(-4.5, -1.7, -1), Color = metal },
		{ Name = "LegRight", Kind = "Block", Size = Vector3.new(0.3, 1.4, 0.3), CFrame = at(4.5, -1.7, -1), Color = metal },
		{ Name = "WheelLeft", Kind = "Cylinder", Size = Vector3.new(0.7, 1.7, 1.7), CFrame = at(-4.5, -2.05, -1), Color = tyre },
		{ Name = "WheelRight", Kind = "Cylinder", Size = Vector3.new(0.7, 1.7, 1.7), CFrame = at(4.5, -2.05, -1), Color = tyre },
		{ Name = "NoseStrut", Kind = "Block", Size = Vector3.new(0.3, 1.3, 0.3), CFrame = at(0, -1.8, -9.6), Color = metal },
		{ Name = "NoseWheel", Kind = "Cylinder", Size = Vector3.new(0.55, 1.5, 1.5), CFrame = at(0, -2.15, -9.6), Color = tyre },
	},
}

-- Makes a plane's parts under `parent`, anchored and without collisions. Returns a
-- list of { part, offset, spin, disc }: set each part's CFrame to the plane's CFrame
-- times its offset, turning the ones marked spin about their own Z first.
--
-- `meshes` (optional) is a folder of smooth models kept in the place file, one Model
-- per plane key, each holding a MeshPart called Body. A plane that has one is drawn as
-- that mesh. The model may also hold a MeshPart called Propeller, which turns with the
-- engine; without one the propeller is still made of parts (the shape marked Spin).
-- The blur of the turning propeller (the shape marked Disc) is always a part.
-- Attributes place them: Fit (CFrame) on each MeshPart is where it sits from the
-- plane's centre, and PropShift (Vector3) on Body moves the part-built propeller and
-- blur to the mesh's nose. studio/fit_plane_meshes.luau sets them.
function PlaneModels.build(key, parent, meshes)
	local entries = {}
	local model = meshes and meshes:FindFirstChild(key)
	local body = model and model:FindFirstChild("Body")
	local propShift = Vector3.zero
	if body then
		local part = body:Clone()
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = true
		part.Parent = parent
		local fit = body:GetAttribute("Fit")
		table.insert(entries, { part = part, offset = if typeof(fit) == "CFrame" then fit else CFrame.new(), spin = false, disc = false })
		local shift = body:GetAttribute("PropShift")
		propShift = if typeof(shift) == "Vector3" then shift else propShift
	end
	local meshProp = body and model:FindFirstChild("Propeller")
	if meshProp then
		local part = meshProp:Clone()
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = parent
		local fit = meshProp:GetAttribute("Fit")
		table.insert(entries, { part = part, offset = if typeof(fit) == "CFrame" then fit else CFrame.new(), spin = true, disc = false })
	end
	for _, shape in PlaneModels.Shapes[key] do
		if body and not (shape.Disc or (shape.Spin and not meshProp)) then
			continue
		end
		local offset = if body then shape.CFrame + propShift else shape.CFrame
		local part = Instance.new(if shape.Kind == "Wedge" then "WedgePart" else "Part")
		if shape.Kind == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
		elseif shape.Kind == "Ball" then
			part.Shape = Enum.PartType.Ball
		end
		part.Name = shape.Name
		part.Size = shape.Size
		part.Color = shape.Color
		part.Material = Enum.Material.SmoothPlastic
		part.Reflectance = shape.Shine or 0
		part.Transparency = if shape.Disc then 1 else 0
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = shape.Shadow == true
		part.CFrame = offset
		part.Parent = parent
		table.insert(entries, { part = part, offset = offset, spin = shape.Spin == true, disc = shape.Disc == true })
	end
	return entries
end

return PlaneModels
