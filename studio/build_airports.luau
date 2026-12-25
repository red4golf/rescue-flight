-- Builds the airfield at each strip in the open place: runway markings and lights, an
-- apron, buildings, a fuel point and truck, a windsock, a flag, a rescue van and trees.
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

-- What differs between the airfields.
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
	Seal = {
		Wall = Color3.fromRGB(232, 226, 214),
		Roof = Color3.fromRGB(64, 74, 96),
		Hangar = Color3.fromRGB(190, 122, 92),
		HangarWidth = 24,
		Trees = "leafy",
		TreeCount = 8,
	},
	Cedar = {
		Wall = Color3.fromRGB(150, 112, 80),
		Roof = Color3.fromRGB(124, 62, 52),
		Hangar = nil, -- another bush strip
		Trees = "pine",
		TreeCount = 18,
	},
	Drift = {
		Wall = Color3.fromRGB(238, 232, 214),
		Roof = Color3.fromRGB(214, 150, 70),
		Hangar = Color3.fromRGB(150, 180, 170),
		HangarWidth = 22,
		Trees = "leafy",
		TreeCount = 9,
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
	-- A row of windows on the buildings' front face: a pale frame with `count` panes in
	-- it, from z0 to z1, the panes h tall and centred at height y.
	local function windowRow(name, z0, z1, y, h, count, faceX)
		local length = z1 - z0
		local mid = (z0 + z1) / 2
		part(name .. "Frame", Vector3.new(0.3, h + 0.7, length + 0.7), CFrame.new(faceX - 0.12, PAVED + y, mid), white)
		part(name .. "Sill", Vector3.new(0.8, 0.25, length + 1.1), CFrame.new(faceX - 0.35, PAVED + y - h / 2 - 0.45, mid), white)
		local pane = (length - (count - 1) * 0.35) / count
		for index = 1, count do
			local z = z0 + (index - 0.5) * pane + (index - 1) * 0.35
			part(name, Vector3.new(0.3, h, pane), CFrame.new(faceX - 0.24, PAVED + y, z), glass, { Reflectance = 0.35 })
		end
	end
	-- A door in that face with a canopy over it on two posts.
	local function doorway(name, z, w, h, color, faceX)
		part(name .. "Frame", Vector3.new(0.3, h + 0.4, w + 0.6), CFrame.new(faceX - 0.12, PAVED + (h + 0.4) / 2, z), white)
		part(name, Vector3.new(0.3, h, w), CFrame.new(faceX - 0.24, PAVED + h / 2, z), color)
		part(name .. "Glass", Vector3.new(0.3, h * 0.38, w - 0.9), CFrame.new(faceX - 0.3, PAVED + h * 0.68, z), glass, { Reflectance = 0.35 })
		part(name .. "Canopy", Vector3.new(4, 0.35, w + 2.6), CFrame.new(faceX - 2, PAVED + h + 0.9, z), color)
		for _, side in { -1, 1 } do
			part(name .. "Post", Vector3.new(0.3, h + 0.75, 0.3), CFrame.new(faceX - 3.7, PAVED + (h + 0.75) / 2, z + side * (w / 2 + 1)), white)
		end
		part(name .. "Step", Vector3.new(4, 0.3, w + 2.6), CFrame.new(faceX - 2, PAVED + 0.15, z), Color3.fromRGB(150, 152, 158))
	end
	-- A vehicle: a model of parts placed in its own frame, nose along -z, wheels on the
	-- ground. Returns a function that adds a part to it.
	local function vehicle(name, where)
		local model = Instance.new("Model")
		model.Name = name
		model.Parent = airfield
		model:SetAttribute("Home", frame * where)
		return model, function(partName, size, at, color, props)
			local p = part(partName, size, where * at, color, props)
			p.Parent = model
			return p
		end
	end
	local function wheels(add, spots, halfWidth)
		for _, z in spots do
			for _, side in { -1, 1 } do
				add("Wheel", Vector3.new(0.9, 1.9, 1.9), CFrame.new(side * halfWidth, 0.95, z), Color3.fromRGB(30, 30, 34), { Shape = Enum.PartType.Cylinder })
				add("Hub", Vector3.new(0.96, 0.85, 0.85), CFrame.new(side * halfWidth, 0.95, z), Color3.fromRGB(190, 192, 198), { Shape = Enum.PartType.Cylinder })
			end
		end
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
	local trim = style.Wall:Lerp(Color3.new(0, 0, 0), 0.25)
	box("Terminal", termDepth, termHeight, termLength, termX, termZ, style.Wall, { CastShadow = true })
	part("TerminalBase", Vector3.new(termDepth + 0.5, 1.1, termLength + 0.5), CFrame.new(termX, PAVED + 0.55, termZ), trim)
	part("TerminalRoof", Vector3.new(termDepth + 4, 1, termLength + 4), CFrame.new(termX, PAVED + termHeight + 0.5, termZ), style.Roof)
	part("TerminalFascia", Vector3.new(termDepth + 4.4, 0.35, termLength + 4.4), CFrame.new(termX, PAVED + termHeight + 0.05, termZ), white)
	windowRow("TerminalWindow", termZ - 8, termZ + 14, 5, 3.2, 4, frontX)
	doorway("TerminalDoor", termZ - termLength / 2 + 4, 3.8, 5.6, style.Roof, frontX)
	-- On the roof: an air unit and a vent.
	part("RoofUnit", Vector3.new(4, 1.6, 3), CFrame.new(termX + 4, PAVED + termHeight + 1.8, termZ - 10), Color3.fromRGB(176, 180, 186))
	part("RoofVent", Vector3.new(1.4, 1, 1), CFrame.new(termX - 3, PAVED + termHeight + 1.7, termZ - 4) * CFrame.Angles(0, 0, rad(90)), Color3.fromRGB(150, 154, 160), { Shape = Enum.PartType.Cylinder })
	-- A bench and two planters outside.
	local wood = Color3.fromRGB(150, 108, 72)
	part("Bench", Vector3.new(1.4, 0.3, 5), CFrame.new(frontX - 1.6, PAVED + 1.3, termZ + 4), wood)
	part("BenchBack", Vector3.new(0.3, 1.3, 5), CFrame.new(frontX - 0.9, PAVED + 2, termZ + 4), wood)
	for _, z in { termZ + 2, termZ + 6 } do
		part("BenchLeg", Vector3.new(1.2, 1.2, 0.3), CFrame.new(frontX - 1.6, PAVED + 0.6, z), Color3.fromRGB(70, 72, 78))
	end
	for _, z in { termZ - 3, termZ + 11 } do
		part("Planter", Vector3.new(1.8, 1.3, 1.8), CFrame.new(frontX - 1.6, PAVED + 0.65, z), trim)
		part("PlanterBush", Vector3.new(2.2, 2, 2.2), CFrame.new(frontX - 1.6, PAVED + 2, z), Color3.fromRGB(74, 136, 70), { Shape = Enum.PartType.Ball })
	end
	local board = part("TownSign", Vector3.new(0.5, 3, 26), CFrame.new(frontX - 2.1, PAVED + termHeight + 2.5, termZ), Color3.fromRGB(30, 36, 48))
	sign(board, Enum.NormalId.Left, strip.Town:upper(), white)
	if style.Tower then
		-- A small control cab on the roof, with a rail round it, a mast, and a beacon the
		-- client turns: the part named BeaconLamp, about its Pivot.
		local cabX, cabZ, cabY = termX + 2, termZ + 8, PAVED + termHeight
		part("TowerCab", Vector3.new(9, 6, 9), CFrame.new(cabX, cabY + 4, cabZ), style.Wall)
		part("TowerGlass", Vector3.new(9.4, 2.4, 9.4), CFrame.new(cabX, cabY + 5, cabZ), glass, { Reflectance = 0.35 })
		for _, corner in { { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } } do
			part("TowerPost", Vector3.new(0.5, 2.5, 0.5), CFrame.new(cabX + corner[1] * 4.55, cabY + 5, cabZ + corner[2] * 4.55), style.Wall)
		end
		part("TowerRoof", Vector3.new(11, 0.8, 11), CFrame.new(cabX, cabY + 7.4, cabZ), style.Roof)
		for _, side in { -1, 1 } do
			part("TowerRail", Vector3.new(11.6, 0.2, 0.2), CFrame.new(cabX, cabY + 2.2, cabZ + side * 5.8), white)
			part("TowerRail", Vector3.new(0.2, 0.2, 11.6), CFrame.new(cabX + side * 5.8, cabY + 2.2, cabZ), white)
		end
		part("TowerMast", Vector3.new(0.3, 6, 0.3), CFrame.new(cabX + 4, cabY + 10.8, cabZ - 4), white)
		part("TowerMastLight", Vector3.new(0.7, 0.7, 0.7), CFrame.new(cabX + 4, cabY + 14, cabZ - 4), Color3.fromRGB(255, 70, 60), { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon })
		part("BeaconBase", Vector3.new(1.4, 1, 1.4), CFrame.new(cabX, cabY + 8.3, cabZ), Color3.fromRGB(70, 72, 78))
		local lamp = part("BeaconLamp", Vector3.new(3.6, 0.9, 0.9), CFrame.new(cabX, cabY + 9.2, cabZ), Color3.fromRGB(120, 255, 150), { Material = Enum.Material.Neon })
		lamp:SetAttribute("Pivot", lamp.CFrame)
	end

	-- A flagpole by the terminal door. The client flies the part named Flag from its
	-- Pivot, the top of the pole, in the day's wind.
	local flagX, flagZ, flagHeight = frontX - 7, termZ - termLength / 2 - 3, 17
	part("FlagPole", Vector3.new(0.4, flagHeight, 0.4), CFrame.new(flagX, PAVED + flagHeight / 2, flagZ), white)
	part("FlagPoleBase", Vector3.new(1.6, 0.5, 1.6), CFrame.new(flagX, PAVED + 0.25, flagZ), Color3.fromRGB(150, 152, 158))
	part("FlagPoleTop", Vector3.new(0.7, 0.7, 0.7), CFrame.new(flagX, PAVED + flagHeight + 0.2, flagZ), yellow, { Shape = Enum.PartType.Ball })
	local flag = part("Flag", Vector3.new(5.4, 3.2, 0.12), CFrame.new(flagX + 2.7, PAVED + flagHeight - 1.8, flagZ), style.Roof)
	flag:SetAttribute("Pivot", (frame * CFrame.new(flagX, PAVED + flagHeight - 1.8, flagZ)).Position)
	part("FlagBand", Vector3.new(5.4, 1, 0.14), CFrame.new(flagX + 2.7, PAVED + flagHeight - 1.8, flagZ), white).Parent = flag

	-- The animal shelter and vet, with a fenced yard and a kennel.
	local shelterDepth, shelterLength, shelterHeight = 16, 24, 7.5
	local shelterX, shelterZ = frontX + shelterDepth / 2, 8
	local shelterGreen = Color3.fromRGB(70, 150, 85)
	box("Shelter", shelterDepth, shelterHeight, shelterLength, shelterX, shelterZ, style.Wall, { CastShadow = true })
	part("ShelterBase", Vector3.new(shelterDepth + 0.5, 1.1, shelterLength + 0.5), CFrame.new(shelterX, PAVED + 0.55, shelterZ), trim)
	part("ShelterRoof", Vector3.new(shelterDepth + 3, 1, shelterLength + 3), CFrame.new(shelterX, PAVED + shelterHeight + 0.5, shelterZ), shelterGreen)
	part("ShelterFascia", Vector3.new(shelterDepth + 3.4, 0.35, shelterLength + 3.4), CFrame.new(shelterX, PAVED + shelterHeight + 0.05, shelterZ), white)
	windowRow("ShelterWindow", shelterZ - 1, shelterZ + 9, 4.4, 2.8, 3, frontX)
	doorway("ShelterDoor", shelterZ - 7, 3.4, 5.2, shelterGreen, frontX)
	-- A green cross for the vet, beside the door.
	part("VetCross", Vector3.new(0.2, 1.6, 0.5), CFrame.new(frontX - 0.2, PAVED + 5.2, shelterZ - 10.4), shelterGreen)
	part("VetCross", Vector3.new(0.2, 0.5, 1.6), CFrame.new(frontX - 0.2, PAVED + 5.2, shelterZ - 10.4), shelterGreen)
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
		local door = Color3.fromRGB(58, 64, 76)
		box("Hangar", depth, wall, width, x, z, style.Hangar, { CastShadow = true })
		-- A barrel roof: a cylinder's axis is its x, which here runs away from the runway.
		part("HangarRoof", Vector3.new(depth, width, width), CFrame.new(x, PAVED + wall, z), style.Hangar, { Shape = Enum.PartType.Cylinder })
		-- A rim round the front of the roof, and ribs along it.
		part("HangarRim", Vector3.new(0.6, width + 0.8, width + 0.8), CFrame.new(frontX + 0.1, PAVED + wall, z), white, { Shape = Enum.PartType.Cylinder })
		for rib = 1, 3 do
			part("HangarRib", Vector3.new(0.4, width + 0.4, width + 0.4), CFrame.new(frontX + rib * depth / 4, PAVED + wall, z), style.Hangar:Lerp(Color3.new(0, 0, 0), 0.15), { Shape = Enum.PartType.Cylinder })
		end
		-- Two sliding doors of ribbed panels, each with a window, under a rail.
		part("HangarDoor", Vector3.new(0.4, wall + 2, width - 6), CFrame.new(frontX - 0.15, PAVED + (wall + 2) / 2, z), door)
		local panels = 8
		local panel = (width - 6) / panels
		for index = 1, panels do
			local pz = z - (width - 6) / 2 + (index - 0.5) * panel
			part("HangarDoorRib", Vector3.new(0.5, wall + 2, 0.25), CFrame.new(frontX - 0.22, PAVED + (wall + 2) / 2, pz - panel / 2 + 0.12), door:Lerp(Color3.new(1, 1, 1), 0.18))
			if index % 2 == 0 then
				part("HangarDoorWindow", Vector3.new(0.5, 1.4, panel - 0.9), CFrame.new(frontX - 0.24, PAVED + wall * 0.72, pz), glass, { Reflectance = 0.35 })
			end
		end
		part("HangarDoorRail", Vector3.new(0.7, 0.4, width - 4), CFrame.new(frontX - 0.25, PAVED + wall + 2.2, z), white)
		part("HangarDoorSplit", Vector3.new(0.6, wall + 2, 0.4), CFrame.new(frontX - 0.26, PAVED + (wall + 2) / 2, z), style.Hangar)
		local number = part("HangarSign", Vector3.new(0.3, 2, 9), CFrame.new(frontX - 0.5, PAVED + wall + 4.2, z), Color3.fromRGB(30, 36, 48))
		sign(number, Enum.NormalId.Left, "HANGAR 1", white)
	else
		local x, z = frontX + 6, 46
		box("Shed", 12, 6, 14, x, z, style.Wall, { CastShadow = true })
		part("ShedRoof", Vector3.new(14, 0.8, 16), CFrame.new(x, PAVED + 6.4, z), style.Roof)
		part("ShedDoor", Vector3.new(0.3, 4.6, 5), CFrame.new(frontX - 0.1, PAVED + 2.3, z), Color3.fromRGB(58, 64, 76))
		for plank = -1, 1 do
			part("ShedDoorPlank", Vector3.new(0.36, 4.6, 0.15), CFrame.new(frontX - 0.12, PAVED + 2.3, z + plank * 1.25), Color3.fromRGB(84, 90, 102))
		end
		part("ShedWindow", Vector3.new(0.3, 1.6, 2.2), CFrame.new(frontX - 0.12, PAVED + 4, z - 5), glass, { Reflectance = 0.35 })
		-- Firewood stacked beside it.
		for row = 0, 2 do
			part("Logs", Vector3.new(5, 1, 1), CFrame.new(frontX + 3, PAVED + 0.5 + row, z + 9.4), trunk, { Shape = Enum.PartType.Cylinder })
		end
	end

	-- Lamps along the front of the buildings.
	for _, z in { -58, -10, 28 } do
		part("LampPole", Vector3.new(0.35, 11, 0.35), CFrame.new(frontX - 5, PAVED + 5.5, z), Color3.fromRGB(70, 72, 78))
		part("LampArm", Vector3.new(2.4, 0.25, 0.25), CFrame.new(frontX - 6.1, PAVED + 10.9, z), Color3.fromRGB(70, 72, 78))
		part("LampHead", Vector3.new(1.3, 0.3, 0.8), CFrame.new(frontX - 7, PAVED + 10.7, z), Color3.fromRGB(255, 244, 214), { Material = Enum.Material.Neon })
	end

	-- Fuel: a tank on a stand and a pump, with the fuel truck beside them.
	local fuelX, fuelZ = 72, -66
	part("FuelTank", Vector3.new(9, 4, 4), CFrame.new(fuelX + 14, PAVED + 3.4, fuelZ) * CFrame.Angles(0, rad(90), 0), white, { Shape = Enum.PartType.Cylinder })
	part("FuelTankBand", Vector3.new(1, 4.1, 4.1), CFrame.new(fuelX + 14, PAVED + 3.4, fuelZ) * CFrame.Angles(0, rad(90), 0), Color3.fromRGB(196, 52, 48), { Shape = Enum.PartType.Cylinder })
	for _, z in { -3, 3 } do
		part("FuelStand", Vector3.new(3.4, 1.4, 0.5), CFrame.new(fuelX + 14, PAVED + 0.7, fuelZ + z), Color3.fromRGB(120, 124, 130))
	end
	part("FuelPump", Vector3.new(1.6, 3.4, 2.2), CFrame.new(fuelX, PAVED + 1.7, fuelZ), Color3.fromRGB(196, 52, 48))
	part("FuelPumpTop", Vector3.new(1.7, 0.8, 2.3), CFrame.new(fuelX, PAVED + 3.2, fuelZ), white)
	part("FuelPumpDial", Vector3.new(0.2, 0.9, 1.4), CFrame.new(fuelX - 0.82, PAVED + 2.4, fuelZ), Color3.fromRGB(30, 36, 48))
	part("FuelPad", Vector3.new(14, 0.1, 14), CFrame.new(fuelX - 5, paint, fuelZ), Color3.fromRGB(96, 98, 106))

	local red = Color3.fromRGB(196, 52, 48)
	local dark = Color3.fromRGB(44, 46, 52)
	local lampGlow = Color3.fromRGB(255, 244, 200)
	local _, truck = vehicle("FuelTruck", CFrame.new(fuelX - 6, PAVED, fuelZ + 1) * CFrame.Angles(0, rad(96), 0))
	truck("Chassis", Vector3.new(4.2, 1, 11.4), CFrame.new(0, 1.5, 0), dark)
	truck("Cab", Vector3.new(4.2, 2.7, 2.6), CFrame.new(0, 3.35, -3.6), red)
	truck("Bonnet", Vector3.new(4.2, 1.5, 1.6), CFrame.new(0, 2.75, -5), red)
	truck("Screen", Vector3.new(3.8, 1.2, 0.2), CFrame.new(0, 3.9, -4.92), glass, { Reflectance = 0.35 })
	truck("SideGlass", Vector3.new(4.3, 1.1, 1.6), CFrame.new(0, 3.9, -3.5), glass, { Reflectance = 0.35 })
	truck("Tank", Vector3.new(7, 3.5, 3.5), CFrame.new(0, 3.75, 1.9) * CFrame.Angles(0, rad(90), 0), white, { Shape = Enum.PartType.Cylinder })
	truck("TankBand", Vector3.new(1.1, 3.6, 3.6), CFrame.new(0, 3.75, 1.9) * CFrame.Angles(0, rad(90), 0), red, { Shape = Enum.PartType.Cylinder })
	truck("TankHatch", Vector3.new(0.4, 1.2, 1.2), CFrame.new(0, 5.5, 1.9) * CFrame.Angles(0, 0, rad(90)), Color3.fromRGB(150, 154, 160), { Shape = Enum.PartType.Cylinder })
	truck("Bumper", Vector3.new(4.4, 0.5, 0.4), CFrame.new(0, 1.3, -5.9), Color3.fromRGB(190, 192, 198))
	for _, side in { -1, 1 } do
		truck("Headlight", Vector3.new(0.8, 0.5, 0.2), CFrame.new(side * 1.5, 2.4, -5.85), lampGlow, { Material = Enum.Material.Neon })
		truck("TailLight", Vector3.new(0.6, 0.4, 0.2), CFrame.new(side * 1.6, 1.7, 5.72), Color3.fromRGB(255, 60, 50), { Material = Enum.Material.Neon })
	end
	wheels(truck, { -4.2, 2.2, 4.4 }, 2.05)

	-- The rescue van, by the shelter. The client drives it in from Away (up the apron)
	-- to Home as a plane comes in with animals for this strip.
	local vanX, vanZ = frontX - 14, 34
	local vanModel, van = vehicle("Van", CFrame.new(vanX, PAVED, vanZ))
	vanModel:SetAttribute("Away", frame * CFrame.new(vanX, PAVED, vanZ + 40))
	van("Body", Vector3.new(4.4, 1.7, 10.6), CFrame.new(0, 1.75, 0), white)
	van("Box", Vector3.new(4.4, 2.7, 6.8), CFrame.new(0, 3.95, 1.9), white)
	van("Cab", Vector3.new(4.2, 2, 2.4), CFrame.new(0, 3.6, -2.7), white)
	van("Screen", Vector3.new(4.2, 2, 1.5), CFrame.new(0, 3.6, -4.65), glass, { Wedge = true, Reflectance = 0.35 })
	van("SideGlass", Vector3.new(4.3, 1.1, 1.7), CFrame.new(0, 3.9, -2.8), glass, { Reflectance = 0.35 })
	van("Stripe", Vector3.new(4.5, 0.6, 10.6), CFrame.new(0, 2.1, 0), shelterGreen)
	local plate = van("Plate", Vector3.new(4.5, 1.5, 6), CFrame.new(0, 4.3, 1.9), white)
	sign(plate, Enum.NormalId.Left, "ANIMAL RESCUE", Color3.fromRGB(40, 110, 60))
	sign(plate, Enum.NormalId.Right, "ANIMAL RESCUE", Color3.fromRGB(40, 110, 60))
	van("RearDoorLine", Vector3.new(0.15, 2.4, 0.1), CFrame.new(0, 3.9, 5.31), Color3.fromRGB(150, 154, 160))
	van("LightBar", Vector3.new(2.2, 0.35, 0.6), CFrame.new(0, 4.78, -2.7), Color3.fromRGB(255, 170, 60), { Material = Enum.Material.Neon })
	for _, z in { -5.4, 5.4 } do
		van("Bumper", Vector3.new(4.6, 0.5, 0.4), CFrame.new(0, 1.15, z), dark)
	end
	for _, side in { -1, 1 } do
		van("Headlight", Vector3.new(0.8, 0.5, 0.2), CFrame.new(side * 1.5, 2, -5.35), lampGlow, { Material = Enum.Material.Neon })
		van("TailLight", Vector3.new(0.6, 0.5, 0.2), CFrame.new(side * 1.6, 2, 5.35), Color3.fromRGB(255, 60, 50), { Material = Enum.Material.Neon })
	end
	wheels(van, { -3.4, 3.3 }, 2.05)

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
