-- Builds the inside of the hangar: the room the Hangar screen shows the planes in.
-- Run in Studio's Edit mode. It is a closed box far from the map and high above it,
-- out of sight of any flight, lit from inside. The client stands each plane on the
-- part named Pad and looks at it from the part named Camera (both invisible).

local CENTRE = Vector3.new(6000, 1500, 6000)
local WIDTH, DEPTH, HEIGHT = 150, 134, 40

local old = workspace:FindFirstChild("HangarInterior")
if old then
	old:Destroy()
end
local model = Instance.new("Model")
model.Name = "HangarInterior"

local count = 0
local function part(name, size, cframe, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = CFrame.new(CENTRE) * cframe
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props or {} do
		p[key] = value
	end
	p.Parent = model
	count += 1
	return p
end

local CONCRETE = Color3.fromRGB(128, 132, 138)
local WALL = Color3.fromRGB(176, 186, 198)
local STEEL = Color3.fromRGB(70, 78, 92)
local YELLOW = Color3.fromRGB(235, 190, 50)

-- The shell. The floor's top is at y = 0 of the room.
part("Floor", Vector3.new(WIDTH, 2, DEPTH), CFrame.new(0, -1, 0), CONCRETE, { Material = Enum.Material.Concrete })
part("Roof", Vector3.new(WIDTH, 2, DEPTH), CFrame.new(0, HEIGHT + 1, 0), Color3.fromRGB(96, 104, 118), { CastShadow = true })
part("BackWall", Vector3.new(WIDTH, HEIGHT, 2), CFrame.new(0, HEIGHT / 2, -DEPTH / 2 - 1), WALL, { CastShadow = true })
part("FrontWall", Vector3.new(WIDTH, HEIGHT, 2), CFrame.new(0, HEIGHT / 2, DEPTH / 2 + 1), WALL, { CastShadow = true })
part("LeftWall", Vector3.new(2, HEIGHT, DEPTH), CFrame.new(-WIDTH / 2 - 1, HEIGHT / 2, 0), WALL, { CastShadow = true })
part("RightWall", Vector3.new(2, HEIGHT, DEPTH), CFrame.new(WIDTH / 2 + 1, HEIGHT / 2, 0), WALL, { CastShadow = true })

-- A darker band along the foot of the walls, and the big sliding doors on the back
-- wall, with a strip of bright windows above them.
for _, side in { -1, 1 } do
	part("Skirting", Vector3.new(0.3, 5, DEPTH), CFrame.new(side * (WIDTH / 2 - 0.15), 2.5, 0), STEEL)
end
for index = -2, 1 do
	local x = (index + 0.5) * 22
	part("Door", Vector3.new(21, 24, 0.4), CFrame.new(x, 12, -DEPTH / 2 + 0.2), Color3.fromRGB(92, 104, 124))
	part("DoorWindow", Vector3.new(15, 3.5, 0.3), CFrame.new(x, 19, -DEPTH / 2 + 0.5), Color3.fromRGB(190, 225, 255), { Material = Enum.Material.Neon })
end
part("DoorRail", Vector3.new(92, 1, 1), CFrame.new(0, 24.6, -DEPTH / 2 + 0.5), STEEL)

-- Roof trusses, each with a strip light under it.
for index = -2, 2 do
	local z = index * 20
	part("Truss", Vector3.new(WIDTH, 1.6, 1.2), CFrame.new(0, HEIGHT - 2.4, z), STEEL)
	for _, x in { -30, 0, 30 } do
		local lamp = part("Lamp", Vector3.new(16, 0.5, 1.6), CFrame.new(x, HEIGHT - 3.6, z), Color3.fromRGB(255, 244, 220), { Material = Enum.Material.Neon })
		if index % 2 == 0 then
			local light = Instance.new("PointLight")
			light.Range = 60
			light.Brightness = 0.9
			light.Color = Color3.fromRGB(255, 240, 215)
			light.Shadows = false
			light.Parent = lamp
		end
	end
end

-- Floor paint: a parking circle with a centre line.
local ring = part("ParkingRing", Vector3.new(0.1, 80, 80), CFrame.new(0, 0.03, 0) * CFrame.Angles(0, 0, math.rad(90)), YELLOW, { Shape = Enum.PartType.Cylinder })
ring.Transparency = 0.15
part("ParkingFill", Vector3.new(0.12, 78, 78), CFrame.new(0, 0.04, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(120, 124, 130), { Shape = Enum.PartType.Cylinder })
part("CentreLine", Vector3.new(0.8, 0.1, DEPTH - 8), CFrame.new(0, 0.02, 0), YELLOW)

-- Things along the walls: tool chests, a workbench, barrels, a ladder, a tug.
for index, z in { -30, -18, 18, 30 } do
	part("ToolChest", Vector3.new(4, 6, 8), CFrame.new(-WIDTH / 2 + 3, 3, z), if index % 2 == 0 then Color3.fromRGB(190, 60, 50) else Color3.fromRGB(60, 90, 150))
	part("ChestTop", Vector3.new(4.3, 0.4, 8.3), CFrame.new(-WIDTH / 2 + 3, 6.2, z), STEEL)
end
part("Bench", Vector3.new(5, 0.6, 22), CFrame.new(WIDTH / 2 - 3.5, 4.3, -20), Color3.fromRGB(150, 112, 70))
for _, z in { -30, -10 } do
	part("BenchLeg", Vector3.new(4, 4, 0.8), CFrame.new(WIDTH / 2 - 3.5, 2, z), STEEL)
end
for index = 0, 2 do
	part("Barrel", Vector3.new(5, 3.4, 3.4), CFrame.new(WIDTH / 2 - 4, 2.5, 14 + index * 4.2) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(50, 120, 90), { Shape = Enum.PartType.Cylinder })
end
part("TugBody", Vector3.new(7, 3, 11), CFrame.new(-34, 2.4, 34), YELLOW)
part("TugSeat", Vector3.new(4, 2.2, 3), CFrame.new(-34, 5, 36), Color3.fromRGB(40, 44, 52))
for _, x in { -37.6, -30.4 } do
	for _, z in { 30.5, 37.5 } do
		part("TugWheel", Vector3.new(1.2, 2.6, 2.6), CFrame.new(x, 1.3, z), Color3.fromRGB(28, 28, 32), { Shape = Enum.PartType.Cylinder })
	end
end

-- The name on the left wall, facing into the room.
local board = part("NameBoard", Vector3.new(0.4, 8, 46), CFrame.new(-WIDTH / 2 + 0.3, 21, 0), Color3.fromRGB(30, 44, 70))
local face = Instance.new("SurfaceGui")
face.Face = Enum.NormalId.Right
face.CanvasSize = Vector2.new(920, 160)
face.LightInfluence = 0.4
face.Parent = board
local words = Instance.new("TextLabel")
words.Size = UDim2.fromScale(1, 1)
words.BackgroundTransparency = 1
words.Font = Enum.Font.GothamBold
words.TextScaled = true
words.TextColor3 = Color3.fromRGB(255, 230, 170)
words.Text = "GULL HARBOR AIR RESCUE"
words.Parent = face

-- Where the plane stands (its wheels on the top of this part) and where it is seen from.
part("Pad", Vector3.new(4, 0.2, 4), CFrame.new(0, -0.1, 2), CONCRETE, { Transparency = 1 })
part("Camera", Vector3.new(1, 1, 1), CFrame.lookAt(Vector3.new(46, 20, DEPTH / 2 + 2), Vector3.new(-4, -3, 2)), CONCRETE, { Transparency = 1 })

model.Parent = workspace
return string.format("Built the hangar interior: %d parts at %s", count, tostring(CENTRE))
