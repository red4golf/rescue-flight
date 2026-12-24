-- Builds the airfield at each strip in the open place: runway markings and lights, an
-- apron, buildings, a fuel point, a windsock, a rescue van and trees.
-- Run it in Studio's command bar (or through the Studio connection) in Edit mode, after
-- build_greybox.luau and build_terrain.luau. Safe to run again: it replaces each
-- strip's Airfield folder. Rebuilding the terrain fills in the ground this script cuts
-- away under the apron, so run this again after that.
--
-- Nothing here has collisions. Animals wait up to about 50 studs either side of the
-- runway centreline, so buildings stand further out than that, on the right of the
-- strip's heading, and everything is lower than Config.MinAlt.
--
-- Positions are in each strip's own frame: x to the right of its heading, z back along
-- the runway (the heading is -z), y up from the strip's centre.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- A clone avoids a stale cached copy of the module.
local Config = require(ReplicatedStorage.RescueFlight.Config:Clone())
local terrain = workspace.Terrain
local greyBox = workspace:FindFirstChild("GreyBox")
assert(greyBox, "Run build_greybox.luau first")

local PAVED = 2.6 -- the height of the runway's surface
local rad = math.rad

local white = Color3.fromRGB(235, 235, 235)
local yellow = Color3.fromRGB(236, 196, 60)
local tarmac = Color3.fromRGB(78, 80, 88)
local glass = Color3.fromRGB(46, 62, 84)
local trunk = Color3.fromRGB(96, 72, 52)

-- What differs between the three airfields.
local styles = {
	Home = {
		Wall = Color3.fromRGB(226, 222, 210),
		Roof = Color3.fromRGB(170, 70, 60),
		Hangar = Color3.fromRGB(150, 165, 180),
		HangarWidth = 28,
		Tower = true,
		Trees = "leafy",
		TreeCount = 10,
	},
	Remote = {
		Wall = Color3.fromRGB(140, 104, 74),
		Roof = Color3.fromRGB(70, 96, 70),
		Hangar = nil, -- a bush strip: no hangar, just a cabin and a shed
		Trees = "pine",
		TreeCount = 16,
	},
	Diversion = {
		Wall = Color3.fromRGB(214, 224, 226),
		Roof = Color3.fromRGB(60, 110, 150),
		Hangar = Color3.fromRGB(176, 170, 150),
		HangarWidth = 24,
		Trees = "leafy",
		TreeCount = 12,
	},
}

local total = 0

local function build(strip)
	local style = styles[strip.Name]
	local folder = greyBox:FindFirstChild(strip.Name)
	if not style or not folder then
		return
	end
	local old = folder:FindFirstChild("Airfield")
	if old then
		old:Destroy()
	end
	-- Built outside the place and parented once, so Studio never stalls.
	local airfield = Instance.new("Folder")
	airfield.Name = "Airfield"
	local frame = CFrame.new(strip.Center) * CFrame.Angles(0, strip.Yaw, 0)
	local half = strip.Length / 2
	local rng = Random.new(#strip.Name * 101 + 7)

	local function part(name, size, where, color, props)
		local p = Instance.new(if props and props.Wedge then "WedgePart" else "Part")
		p.Name = name
		p.Size = size
		p.CFrame = frame * where
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		if props then
			for key, value in props do
				if key ~= "Wedge" then
					p[key] = value
				end
			end
		end
		p.Parent = airfield
		total += 1
		return p
	end
	-- A box standing on the paved level: x, z are its centre and h its height.
	local function box(name, w, h, d, x, z, color, props)
		return part(name, Vector3.new(w, h, d), CFrame.new(x, PAVED + h / 2, z), color, props)
	end
	-- Words on one face of a part.
	local function sign(on, face, text, textColor, pixelsPerStud)
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = pixelsPerStud or 20
		gui.LightInfluence = 1
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = textColor
		label.Text = text
		label.Parent = gui
		gui.Parent = on
		return gui
	end

	-----------------------------------------------------------------------
	-- Runway markings and lights
	-----------------------------------------------------------------------
	local paint = PAVED + 0.06
	for _, sign_ in { 1, -1 } do
		-- sign_ = 1 is the end a plane flying the strip's heading lands on first.
		local endZ = sign_ * half
		-- Threshold bars.
		for bar = 1, 8 do
			local x = (bar - 4.5) * 6.6
			part("Threshold", Vector3.new(3.6, 0.1, 26), CFrame.new(x, paint, endZ - sign_ * 20), white)
		end
		-- The runway number: the heading, in tens of degrees, of a plane landing at this end.
		local heading = math.deg(-strip.Yaw) + (if sign_ == 1 then 0 else 180)
		local number = math.floor(heading % 360 / 10 + 0.5)
		if number == 0 then
			number = 36
		end
		-- Painted on a plate the colour of the runway: words do not show on a part that
		-- is fully see-through. Turned so the number reads upright on the approach, and
		-- drawn coarsely so the digits fill the plate.
		local runway = folder:FindFirstChild("Runway")
		local plate = part(
			"Number",
			Vector3.new(24, 0.1, 30),
			CFrame.new(0, paint - 0.04, endZ - sign_ * 52) * CFrame.Angles(0, rad(if sign_ == 1 then -90 else 90), 0),
			if runway then runway.Color else tarmac
		)
		sign(plate, Enum.NormalId.Top, string.format("%02d", number), white, 4)
		-- Aiming point.
		for _, x in { -11, 11 } do
			part("AimingPoint", Vector3.new(7, 0.1, 34), CFrame.new(x, paint, endZ - sign_ * 105), white)
		end
		-- Green lights across the threshold.
		for light = 1, 7 do
			part("ThresholdLight", Vector3.new(1.1, 1.1, 1.1), CFrame.new((light - 4) * 9, PAVED + 0.3, endZ + sign_ * 1.5), Color3.fromRGB(80, 255, 120), { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon })
		end
	end
	-- White lights down both edges.
	for z = -half + 40, half - 40, 40 do
		for _, x in { -33, 33 } do
			part("EdgeLight", Vector3.new(1, 1, 1), CFrame.new(x, PAVED + 0.3, z), Color3.fromRGB(255, 250, 225), { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon })
		end
	end

	-----------------------------------------------------------------------
	-- Apron: cut the ground away and lay a slab level with the runway
	-----------------------------------------------------------------------
	local apronMinX, apronMaxX, apronHalfZ = 34, 116, 78
	local apronWidth = apronMaxX - apronMinX
	local apronCentre = CFrame.new((apronMinX + apronMaxX) / 2, 0, 0)
	-- The cut starts inside the runway's own trench, so no ridge of grass is left between the two.
	local cutMinX, cutMaxX = 26, apronMaxX - 2
	terrain:FillBlock(frame * CFrame.new((cutMinX + cutMaxX) / 2, 7, 0), Vector3.new(cutMaxX - cutMinX, 22, apronHalfZ * 2 - 4), Enum.Material.Air)
	part("Apron", Vector3.new(apronWidth, 10, apronHalfZ * 2), apronCentre * CFrame.new(0, PAVED - 5, 0), tarmac)
	-- A yellow line off the runway and along the stands.
	part("TaxiLine", Vector3.new(26, 0.1, 0.8), CFrame.new(apronMinX + 13, paint, 0), yellow)
	part("TaxiLine", Vector3.new(0.8, 0.1, 120), CFrame.new(apronMinX + 26, paint, 0), yellow)

	-----------------------------------------------------------------------
	-- Buildings, along the far side of the apron, facing the runway
	-----------------------------------------------------------------------
	local frontX = 82 -- the face of the buildings nearest the runway

	-- The terminal, with the town's name over the door.
	local termDepth, termLength, termHeight = 20, 34, 9
	local termX, termZ = frontX + termDepth / 2, -34
	box("Terminal", termDepth, termHeight, termLength, termX, termZ, style.Wall, { CastShadow = true })
	part("TerminalRoof", Vector3.new(termDepth + 4, 1, termLength + 4), CFrame.new(termX, PAVED + termHeight + 0.5, termZ), style.Roof)
	part("TerminalWindows", Vector3.new(0.3, 3, termLength - 12), CFrame.new(frontX - 0.1, PAVED + 5, termZ + 3), glass, { Reflectance = 0.3 })
	part("TerminalDoor", Vector3.new(0.3, 5.5, 3.6), CFrame.new(frontX - 0.1, PAVED + 2.75, termZ - termLength / 2 + 4), style.Roof)
	local board = part("TownSign", Vector3.new(0.5, 3, 26), CFrame.new(frontX - 2.1, PAVED + termHeight + 2.5, termZ), Color3.fromRGB(30, 36, 48))
	sign(board, Enum.NormalId.Left, strip.Town:upper(), white)
	if style.Tower then
		-- A small control cab on the roof.
		part("TowerCab", Vector3.new(9, 6, 9), CFrame.new(termX + 2, PAVED + termHeight + 4, termZ + 8), style.Wall)
		part("TowerGlass", Vector3.new(9.4, 2.4, 9.4), CFrame.new(termX + 2, PAVED + termHeight + 5, termZ + 8), glass, { Reflectance = 0.3 })
		part("TowerRoof", Vector3.new(11, 0.8, 11), CFrame.new(termX + 2, PAVED + termHeight + 7.4, termZ + 8), style.Roof)
		part("Beacon", Vector3.new(1.6, 1.6, 1.6), CFrame.new(termX + 2, PAVED + termHeight + 8.6, termZ + 8), Color3.fromRGB(120, 255, 150), { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon })
	end

	-- The animal shelter and vet, with a fenced yard and a kennel.
	local shelterDepth, shelterLength, shelterHeight = 16, 24, 7.5
	local shelterX, shelterZ = frontX + shelterDepth / 2, 8
	box("Shelter", shelterDepth, shelterHeight, shelterLength, shelterX, shelterZ, style.Wall, { CastShadow = true })
	part("ShelterRoof", Vector3.new(shelterDepth + 3, 1, shelterLength + 3), CFrame.new(shelterX, PAVED + shelterHeight + 0.5, shelterZ), Color3.fromRGB(70, 150, 85))
	part("ShelterWindows", Vector3.new(0.3, 2.6, 9), CFrame.new(frontX - 0.1, PAVED + 4.4, shelterZ + 4), glass, { Reflectance = 0.3 })
	part("ShelterDoor", Vector3.new(0.3, 5, 3.2), CFrame.new(frontX - 0.1, PAVED + 2.5, shelterZ - 7), Color3.fromRGB(70, 150, 85))
	local shelterBoard = part("ShelterSign", Vector3.new(0.5, 2.4, 22), CFrame.new(frontX - 1.6, PAVED + shelterHeight + 2.2, shelterZ), Color3.fromRGB(240, 240, 235))
	sign(shelterBoard, Enum.NormalId.Left, "ANIMAL SHELTER + VET", Color3.fromRGB(40, 110, 60))
	-- The yard, in front of the shelter.
	local yardMinX, yardMaxX, yardMinZ, yardMaxZ = frontX - 14, frontX - 0.5, shelterZ - 2, shelterZ + 11
	local fence = Color3.fromRGB(228, 222, 204)
	for _, rail in { 0.9, 1.9 } do
		part("Fence", Vector3.new(yardMaxX - yardMinX, 0.25, 0.25), CFrame.new((yardMinX + yardMaxX) / 2, PAVED + rail, yardMinZ), fence)
		part("Fence", Vector3.new(yardMaxX - yardMinX, 0.25, 0.25), CFrame.new((yardMinX + yardMaxX) / 2, PAVED + rail, yardMaxZ), fence)
		part("Fence", Vector3.new(0.25, 0.25, yardMaxZ - yardMinZ), CFrame.new(yardMinX, PAVED + rail, (yardMinZ + yardMaxZ) / 2), fence)
	end
	for _, z in { yardMinZ, yardMaxZ } do
		for x = yardMinX, yardMaxX, (yardMaxX - yardMinX) / 3 do
			part("FencePost", Vector3.new(0.4, 2.4, 0.4), CFrame.new(x, PAVED + 1.2, z), fence)
		end
	end
	part("YardGrass", Vector3.new(yardMaxX - yardMinX - 0.4, 0.12, yardMaxZ - yardMinZ - 0.4), CFrame.new((yardMinX + yardMaxX) / 2, PAVED + 0.06, (yardMinZ + yardMaxZ) / 2), Color3.fromRGB(104, 150, 80))
	part("Kennel", Vector3.new(3.4, 2.4, 3), CFrame.new(yardMaxX - 3, PAVED + 1.2, yardMaxZ - 2.6), Color3.fromRGB(170, 120, 80))
	part("KennelRoof", Vector3.new(4, 0.5, 3.6), CFrame.new(yardMaxX - 3, PAVED + 2.65, yardMaxZ - 2.6), style.Roof)
	part("KennelDoor", Vector3.new(0.2, 1.5, 1.3), CFrame.new(yardMaxX - 4.75, PAVED + 0.75, yardMaxZ - 2.6), Color3.fromRGB(40, 32, 28))

	-- The hangar, or at a bush strip a tool shed.
	if style.Hangar then
		local width, depth, wall = style.HangarWidth, 26, 7
		local x, z = frontX + depth / 2, 50
		box("Hangar", depth, wall, width, x, z, style.Hangar, { CastShadow = true })
		-- A barrel roof: a cylinder's axis is its x, which here runs away from the runway.
		part("HangarRoof", Vector3.new(depth, width, width), CFrame.new(x, PAVED + wall, z), style.Hangar, { Shape = Enum.PartType.Cylinder })
		part("HangarDoor", Vector3.new(0.4, wall + 2, width - 6), CFrame.new(frontX - 0.15, PAVED + (wall + 2) / 2, z), Color3.fromRGB(58, 64, 76))
		part("HangarDoorSplit", Vector3.new(0.5, wall + 2, 0.4), CFrame.new(frontX - 0.2, PAVED + (wall + 2) / 2, z), style.Hangar)
	else
		local x, z = frontX + 6, 46
		box("Shed", 12, 6, 14, x, z, style.Wall, { CastShadow = true })
		part("ShedRoof", Vector3.new(14, 0.8, 16), CFrame.new(x, PAVED + 6.4, z), style.Roof)
		part("ShedDoor", Vector3.new(0.3, 4.6, 5), CFrame.new(frontX - 0.1, PAVED + 2.3, z), Color3.fromRGB(58, 64, 76))
		-- Firewood stacked beside it.
		for row = 0, 2 do
			part("Logs", Vector3.new(5, 1, 1), CFrame.new(frontX + 3, PAVED + 0.5 + row, z + 9.4), trunk, { Shape = Enum.PartType.Cylinder })
		end
	end

	-- Fuel: a tank on a stand and a pump.
	local fuelX, fuelZ = 72, -66
	part("FuelTank", Vector3.new(9, 4, 4), CFrame.new(fuelX + 14, PAVED + 3.4, fuelZ) * CFrame.Angles(0, rad(90), 0), white, { Shape = Enum.PartType.Cylinder })
	for _, z in { -3, 3 } do
		part("FuelStand", Vector3.new(3.4, 1.4, 0.5), CFrame.new(fuelX + 14, PAVED + 0.7, fuelZ + z), Color3.fromRGB(120, 124, 130))
	end
	part("FuelPump", Vector3.new(1.6, 3.4, 2.2), CFrame.new(fuelX, PAVED + 1.7, fuelZ), Color3.fromRGB(196, 52, 48))
	part("FuelPumpTop", Vector3.new(1.7, 0.8, 2.3), CFrame.new(fuelX, PAVED + 3.2, fuelZ), white)
	part("FuelPad", Vector3.new(14, 0.1, 14), CFrame.new(fuelX - 5, paint, fuelZ), Color3.fromRGB(96, 98, 106))

	-- The rescue van, parked outside the shelter.
	local vanX, vanZ = frontX - 22, 24
	local vanFrame = CFrame.new(vanX, PAVED, vanZ) * CFrame.Angles(0, rad(-12), 0)
	part("VanBody", Vector3.new(4.4, 3.6, 7.4), vanFrame * CFrame.new(0, 2.6, 1), white)
	part("VanCab", Vector3.new(4.4, 2.4, 2.6), vanFrame * CFrame.new(0, 2, -4), white)
	part("VanScreen", Vector3.new(4, 1.3, 0.3), vanFrame * CFrame.new(0, 2.5, -5.3), glass, { Reflectance = 0.3 })
	part("VanStripe", Vector3.new(4.5, 0.7, 7.4), vanFrame * CFrame.new(0, 2.4, 1), Color3.fromRGB(70, 150, 85))
	for _, wheel in { { -2.2, -3.6 }, { 2.2, -3.6 }, { -2.2, 2.8 }, { 2.2, 2.8 } } do
		part("VanWheel", Vector3.new(0.6, 1.6, 1.6), vanFrame * CFrame.new(wheel[1], 0.8, wheel[2]), Color3.fromRGB(34, 34, 38), { Shape = Enum.PartType.Cylinder })
	end

	-- The windsock, on the grass across the runway from the buildings, far enough out
	-- that it never stands among waiting animals or looms in the camera. The client
	-- turns the sock to the wind: it is the part named Windsock, and Pivot is the top
	-- of the pole.
	local poleX, poleZ, poleHeight = -66, -110, 13
	local ground = PAVED + 0.4
	part("WindsockPole", Vector3.new(0.5, poleHeight, 0.5), CFrame.new(poleX, ground + poleHeight / 2, poleZ), white)
	part("WindsockBase", Vector3.new(3, 0.6, 3), CFrame.new(poleX, ground + 0.3, poleZ), Color3.fromRGB(196, 52, 48))
	local pivot = (frame * CFrame.new(poleX, ground + poleHeight - 0.8, poleZ)).Position
	local sock = part("Windsock", Vector3.new(7, 1.7, 1.7), CFrame.new(poleX + 3.5, ground + poleHeight - 0.8, poleZ), Color3.fromRGB(255, 130, 40), { Shape = Enum.PartType.Cylinder })
	sock:SetAttribute("Pivot", pivot)

	-----------------------------------------------------------------------
	-- Trees, behind the buildings and along the far side, standing on the ground
	-----------------------------------------------------------------------
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = { terrain }
	local planted, tries = 0, 0
	while planted < style.TreeCount and tries < 200 do
		tries += 1
		-- Mostly behind the buildings; a few on the other side of the runway.
		local x = if rng:NextNumber() < 0.7 then rng:NextNumber(124, 190) else -rng:NextNumber(100, 170)
		local z = rng:NextNumber(-half - 20, half + 20)
		local world = (frame * CFrame.new(x, 0, z)).Position
		local hit = workspace:Raycast(world + Vector3.new(0, 120, 0), Vector3.new(0, -160, 0), rayParams)
		if hit and hit.Material ~= Enum.Material.Water and hit.Material ~= Enum.Material.Sand and hit.Position.Y < 12 then
			planted += 1
			local base = CFrame.new(x, hit.Position.Y - strip.Center.Y - 0.5, z)
			local scale = rng:NextNumber(0.8, 1.2)
			local upright = CFrame.Angles(0, 0, rad(90)) -- stands a cylinder on end
			if style.Trees == "pine" then
				part("TreeTrunk", Vector3.new(4 * scale, 1.1, 1.1), base * CFrame.new(0, 2 * scale, 0) * upright, trunk, { Shape = Enum.PartType.Cylinder })
				local green = Color3.fromRGB(46, 92 + rng:NextInteger(-8, 10), 62)
				for tier, width in { 7.5, 5.6, 3.6 } do
					part("TreeTier", Vector3.new(3.4 * scale, width * scale, width * scale), base * CFrame.new(0, (2.6 + tier * 2.5) * scale, 0) * upright, green, { Shape = Enum.PartType.Cylinder })
				end
			else
				part("TreeTrunk", Vector3.new(5 * scale, 1.2, 1.2), base * CFrame.new(0, 2.5 * scale, 0) * upright, trunk, { Shape = Enum.PartType.Cylinder })
				local green = Color3.fromRGB(70, 128 + rng:NextInteger(-12, 12), 64)
				part("TreeCrown", Vector3.new(8, 7, 8) * scale, base * CFrame.new(0, 7.2 * scale, 0), green, { Shape = Enum.PartType.Ball })
				part("TreeCrown", Vector3.new(5.5, 5, 5.5) * scale, base * CFrame.new(2.4 * scale, 9.6 * scale, 1 * scale), green, { Shape = Enum.PartType.Ball })
			end
		end
	end

	airfield.Parent = folder
	return planted
end

local report = {}
for _, strip in Config.Strips do
	local planted = build(strip)
	table.insert(report, string.format("%s: %s trees", strip.Town, tostring(planted)))
	task.wait()
end
return string.format("%d parts. %s", total, table.concat(report, ", "))
