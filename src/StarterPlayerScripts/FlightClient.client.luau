-- Grey-box flight prototype: plane, camera, controls, HUD, the request board and the
-- flight each request sends the pilot on.
-- Everything here is local to the player; nothing is replicated yet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("RescueFlight")
local Config = require(shared:WaitForChild("Config"))
local FlightModel = require(shared:WaitForChild("FlightModel"))
local Requests = require(shared:WaitForChild("Requests"))

local context = ReplicatedStorage:WaitForChild("Inputs"):WaitForChild("FlightContext")
local steerAction = context:WaitForChild("Steer")
local boostAction = context:WaitForChild("Boost")
local actAction = context:WaitForChild("Act")

local STICK_RADIUS = 70 -- pixels of drag for full deflection

local function new(class, props, parent)
	local inst = Instance.new(class)
	for key, value in props do
		inst[key] = value
	end
	inst.Parent = parent
	return inst
end

local stripsByName = {}
for _, strip in Config.Strips do
	stripsByName[strip.Name] = strip
end

-- Strips are known in code by Name and to the player by Town.
local function town(name)
	return stripsByName[name].Town
end

---------------------------------------------------------------------------
-- Plane (grey boxes)
---------------------------------------------------------------------------

local world = new("Folder", { Name = "LocalFlight" }, workspace)
local planeParts = {}

local function planePart(name, size, offset, color)
	local part = new("Part", {
		Name = name,
		Size = size,
		Color = color,
		Material = Enum.Material.SmoothPlastic,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	}, world)
	table.insert(planeParts, { part = part, offset = offset })
end

local grey = Color3.fromRGB(190, 190, 195)
local dark = Color3.fromRGB(90, 90, 100)
planePart("Fuselage", Vector3.new(4, 4, 18), CFrame.new(0, 0, 0), grey)
planePart("Wing", Vector3.new(32, 0.6, 6), CFrame.new(0, 1.6, -1), grey)
planePart("Tailplane", Vector3.new(11, 0.5, 3), CFrame.new(0, 0.5, 8), grey)
planePart("Fin", Vector3.new(0.6, 5, 4), CFrame.new(0, 3.5, 8), dark)
planePart("Nose", Vector3.new(3, 3, 2), CFrame.new(0, 0, -10), dark)

local markers = {} -- strip name labels, made once the HUD exists

-- Approach gates built by studio/build_greybox.luau, grouped by runway end so the
-- set the plane is lined up with can light up.
local gateSets = {}
local greyBox = workspace:WaitForChild("GreyBox")
for _, strip in Config.Strips do
	local sets = { [1] = {}, [-1] = {} }
	for _, part in greyBox:WaitForChild(strip.Name):GetChildren() do
		local sign = part:GetAttribute("End")
		if sign and sets[sign] then
			table.insert(sets[sign], { part = part, color = part.Color })
		end
	end
	gateSets[strip.Name] = sets
end

local litGates = nil
local function lightGates(set)
	if set == litGates then
		return
	end
	if litGates then
		for _, gate in litGates do
			gate.part.Color = gate.color
			gate.part.Transparency = 0.2
		end
	end
	litGates = set
	if set then
		for _, gate in set do
			gate.part.Color = Color3.new(1, 1, 1)
			gate.part.Transparency = 0
		end
	end
end

-- Storm cells are rebuilt for each board, animals for each request.
local stormFolder = new("Folder", { Name = "Storm" }, world)
local crateFolder = new("Folder", { Name = "Animals" }, world)

-- Streaks hanging in the air ahead of the plane: they show airspeed as they pass.
local STREAK_COUNT = 16
local streaks = {}
for index = 1, STREAK_COUNT do
	streaks[index] = {
		part = new("Part", {
			Name = "Streak",
			Size = Vector3.new(0.25, 0.25, 10),
			Color = Color3.new(1, 1, 1),
			Material = Enum.Material.Neon,
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}, world),
	}
end

-- Sound. Asset ids live in Config.Sounds; an empty id leaves that sound out.
local audioOut = new("AudioDeviceOutput", { Name = "FlightAudioOut" }, world)
local function loopingSound(name, asset)
	if not asset or asset == "" then
		return nil
	end
	local audio = new("AudioPlayer", { Name = name, Asset = asset, Looping = true, Volume = 0 }, world)
	new("Wire", { SourceInstance = audio, TargetInstance = audioOut }, audio)
	audio:Play()
	return audio
end
local engineSound = loopingSound("Engine", Config.Sounds.Engine)
local stormSound = loopingSound("StormWind", Config.Sounds.Storm)

---------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------

-- Full-screen layer under the HUD. It ignores device safe areas so its coordinates
-- match the camera's: it holds the steering pad and the labels pinned to the world.
local fullGui = new("ScreenGui", {
	Name = "FlightWorldLayer",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ScreenInsets = Enum.ScreenInsets.None,
	DisplayOrder = 0,
}, player:WaitForChild("PlayerGui"))

local gui = new("ScreenGui", {
	Name = "FlightHud",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 1,
}, player:WaitForChild("PlayerGui"))

-- The HUD is laid out in pixels for a desktop window; shrink it on short screens.
local hudScale = new("UIScale", {}, gui)
local function fitHud()
	hudScale.Scale = math.clamp(workspace.CurrentCamera.ViewportSize.Y / 450, 0.75, 1)
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitHud)
fitHud()

local steerPad = new("TextButton", {
	Name = "SteerPad",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 1,
}, fullGui)

local stickRing = new("Frame", {
	Size = UDim2.fromOffset(STICK_RADIUS * 2, STICK_RADIUS * 2),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.85,
	Visible = false,
	ZIndex = 3,
}, fullGui)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, stickRing)
local stickKnob = new("Frame", {
	Size = UDim2.fromOffset(44, 44),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.4,
	ZIndex = 3,
}, stickRing)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, stickKnob)

-- Labels pinned to points in the world. They live in the HUD and are moved every
-- frame, rather than being BillboardGuis.
local worldLabels = {}
local function worldLabel(position, maxDistance, color)
	local entry = {
		position = position,
		maxDistance = maxDistance,
		label = new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(150, 44),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 16,
			TextColor3 = color,
			TextStrokeTransparency = 0.4,
			Text = "",
			Visible = false,
			ZIndex = 2,
		}, fullGui),
	}
	table.insert(worldLabels, entry)
	return entry
end

local function removeWorldLabel(entry)
	entry.label:Destroy()
	local index = table.find(worldLabels, entry)
	if index then
		table.remove(worldLabels, index)
	end
end

for _, strip in Config.Strips do
	local entry = worldLabel(strip.Center + Vector3.new(0, 70, 0), math.huge, Color3.new(1, 1, 1))
	entry.hideWhenParked = true -- on the ground they only get in the way of the animals' names
	markers[strip.Name] = entry.label
end

local function button(name, text, position, size, color)
	local b = new("TextButton", {
		Name = name,
		Text = text,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = size,
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 20,
		ZIndex = 5,
	}, gui)
	new("UICorner", { CornerRadius = UDim.new(0, 14) }, b)
	return b
end

local boostButton = button("BoostButton", "BOOST", UDim2.new(1, -90, 1, -90), UDim2.fromOffset(120, 120), Color3.fromRGB(200, 110, 40))
boostButton:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
local actButton = button("ActButton", "Take off", UDim2.new(0.5, 0, 1, -70), UDim2.fromOffset(240, 64), Color3.fromRGB(50, 140, 80))

-- Fuel bar and readouts, top centre
local fuelBack = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 56),
	Size = UDim2.fromOffset(300, 22),
	BackgroundColor3 = Color3.fromRGB(30, 30, 35),
	BorderSizePixel = 0,
	ZIndex = 4,
}, gui)
local fuelFill = new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(70, 190, 100),
	BorderSizePixel = 0,
	ZIndex = 4,
}, fuelBack)
local fuelText = new("TextLabel", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = Color3.new(1, 1, 1),
	ZIndex = 5,
}, fuelBack)

local function readout(yOffset, size)
	return new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, yOffset),
		Size = UDim2.fromOffset(560, 24),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = size,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.5,
		Text = "",
		ZIndex = 4,
	}, gui)
end
local targetText = readout(82, 16)
local warnText = readout(106, 18)
local approachText = readout(130, 18)
local messageText = readout(156, 18)
messageText.Size = UDim2.fromOffset(560, 48)
messageText.TextWrapped = true
-- Messages sit just above the action button, clear of the labels pinned to the world.
messageText.AnchorPoint = Vector2.new(0.5, 1)
messageText.Position = UDim2.new(0.5, 0, 1, -110)
messageText.TextYAlignment = Enum.TextYAlignment.Bottom

local statusText = new("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 56),
	Size = UDim2.fromOffset(300, 120),
	TextWrapped = true,
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextColor3 = Color3.new(1, 1, 1),
	TextStrokeTransparency = 0.5,
	TextXAlignment = Enum.TextXAlignment.Right,
	TextYAlignment = Enum.TextYAlignment.Top,
	Text = "",
	ZIndex = 4,
}, gui)

-- Minimap, top left. Up is -Z (outbound).
local bounds = Config.MapBounds
local MAP_WIDTH = 150
local mapScale = MAP_WIDTH / (bounds.MaxX - bounds.MinX)
local map = new("Frame", {
	Position = UDim2.fromOffset(16, 56),
	Size = UDim2.fromOffset(MAP_WIDTH, (bounds.MaxZ - bounds.MinZ) * mapScale),
	BackgroundColor3 = Color3.fromRGB(25, 40, 60),
	BackgroundTransparency = 0.25,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	ZIndex = 4,
}, gui)

local function mapPoint(p)
	return UDim2.fromScale((p.X - bounds.MinX) / (bounds.MaxX - bounds.MinX), (p.Z - bounds.MinZ) / (bounds.MaxZ - bounds.MinZ))
end

local function mapDisc(center, radius, color, transparency)
	local disc = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = mapPoint(center),
		Size = UDim2.fromOffset(radius * 2 * mapScale, radius * 2 * mapScale),
		BackgroundColor3 = color,
		BackgroundTransparency = transparency,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, map)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, disc)
	return disc
end

local stormDiscs = {} -- rebuilt for each board
for _, strip in Config.Strips do
	new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = mapPoint(strip.Center),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = Color3.fromRGB(240, 240, 240),
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(20, 20, 20),
		Text = strip.Label,
		ZIndex = 6,
	}, map)
end
local rangeRing = mapDisc(Vector3.zero, 1, Color3.new(1, 1, 1), 1)
new("UIStroke", { Color = Color3.fromRGB(110, 220, 140), Thickness = 1.5 }, rangeRing)
local mapPlane = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(18, 18),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	TextColor3 = Color3.fromRGB(255, 220, 80),
	Text = "▲",
	ZIndex = 7,
}, map)

local resultPanel = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.42),
	Size = UDim2.fromOffset(440, 230),
	BackgroundColor3 = Color3.fromRGB(20, 25, 35),
	BackgroundTransparency = 0.1,
	Font = Enum.Font.GothamBold,
	TextSize = 20,
	TextColor3 = Color3.new(1, 1, 1),
	TextWrapped = true,
	Visible = false,
	ZIndex = 8,
}, gui)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, resultPanel)

-- The request board: cards from dispatch, shown while the plane is parked with no
-- request in hand. It sits beside the minimap, so the storm can be read while choosing.
local boardPanel = new("Frame", {
	Name = "RequestBoard",
	Position = UDim2.fromOffset(176, 44),
	Size = UDim2.new(1, -184, 1, -52),
	BackgroundColor3 = Color3.fromRGB(20, 25, 35),
	BackgroundTransparency = 0.05,
	BorderSizePixel = 0,
	Active = true,
	Visible = false,
	ZIndex = 8,
}, gui)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, boardPanel)
new("TextLabel", {
	Name = "Title",
	Position = UDim2.fromOffset(14, 6),
	Size = UDim2.new(1, -28, 0, 26),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextColor3 = Color3.new(1, 1, 1),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Requests from dispatch: choose one",
	ZIndex = 9,
}, boardPanel)
local boardCards = new("Frame", {
	Name = "Cards",
	Position = UDim2.fromOffset(8, 36),
	Size = UDim2.new(1, -16, 1, -44),
	BackgroundTransparency = 1,
	ZIndex = 9,
}, boardPanel)
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0, 8),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, boardCards)

---------------------------------------------------------------------------
-- Input: InputActions for keyboard and gamepad, a drag stick for touch and mouse
---------------------------------------------------------------------------

boostAction:WaitForChild("TouchBinding").UIButton = boostButton
actAction:WaitForChild("TouchBinding").UIButton = actButton

local dragInput = nil
local dragOrigin = Vector2.zero
local padSteer = Vector2.zero

local function endDrag()
	dragInput = nil
	padSteer = Vector2.zero
	stickRing.Visible = false
end

steerPad.InputBegan:Connect(function(input)
	if dragInput then
		return
	end
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		dragInput = input
		dragOrigin = Vector2.new(input.Position.X, input.Position.Y)
		-- Input positions share a coordinate space with AbsolutePosition.
		local origin = steerPad.AbsolutePosition
		stickRing.Position = UDim2.fromOffset(dragOrigin.X - origin.X, dragOrigin.Y - origin.Y)
		stickKnob.Position = UDim2.fromScale(0.5, 0.5)
		stickRing.Visible = true
	end
end)

steerPad.InputChanged:Connect(function(input)
	if not dragInput then
		return
	end
	local isTouch = dragInput.UserInputType == Enum.UserInputType.Touch
	if (isTouch and input == dragInput) or (not isTouch and input.UserInputType == Enum.UserInputType.MouseMovement) then
		local offset = (Vector2.new(input.Position.X, input.Position.Y) - dragOrigin) / STICK_RADIUS
		if offset.Magnitude > 1 then
			offset = offset.Unit
		end
		padSteer = Vector2.new(offset.X, -offset.Y) -- drag up to climb
		stickKnob.Position = UDim2.fromScale(0.5 + offset.X / 2, 0.5 + offset.Y / 2)
	end
end)

steerPad.InputEnded:Connect(function(input)
	if not dragInput then
		return
	end
	if input == dragInput or input.UserInputType == dragInput.UserInputType then
		endDrag()
	end
end)

local function readInput()
	local steer = steerAction:GetState() + padSteer
	local boost = boostAction:GetState()
	-- Test hooks: attributes on the player can drive the plane from a script.
	local debugSteer = player:GetAttribute("DebugSteer")
	if typeof(debugSteer) == "Vector2" then
		steer += debugSteer
	end
	if player:GetAttribute("DebugBoost") then
		boost = true
	end
	if steer.Magnitude > 1 then
		steer = steer.Unit
	end
	return { steer = steer, boost = boost }
end

---------------------------------------------------------------------------
-- Mission
---------------------------------------------------------------------------

local seedRandom = Random.new()
local weather, state, mission
local coins = 0
local messageUntil = 0

local function animalNames()
	return Requests.names(mission.animals)
end

-- Puts the request's animals beside a runway, or clears them when aboard. An animal
-- whose kind has a model in ReplicatedStorage.RescueFlight.AnimalModels is shown as
-- itself; the rest wait in crates. They hop to and from the plane rather than popping.
local animalModels = ReplicatedStorage.RescueFlight:FindFirstChild("AnimalModels")
local animalEntries = {}
local animalMoves = {}
local loadingUntil = 0
local TINY = 0.15 -- size of an animal as it goes into, or comes out of, the plane

-- On a small screen the animals are drawn larger still, or they are specks.
local function animalScale()
	local small = math.clamp((1 - hudScale.Scale) / 0.25, 0, 1)
	return Config.AnimalModelScale * (1 + (Config.AnimalSmallScreenScale - 1) * small)
end

-- `position` is the centre of the crate-sized space the animal stands in.
local function poseAnimal(entry, position, facing, scale)
	if entry.isModel then
		entry.instance:ScaleTo(animalScale() * scale)
		local feet = position - Vector3.new(0, 3, 0)
		entry.instance:PivotTo(CFrame.lookAt(feet, feet + facing))
	else
		entry.instance.Size = Vector3.one * 6 * scale
		entry.instance.CFrame = CFrame.lookAt(position, position + facing)
	end
end

local function labelAnimal(entry)
	-- Staggered heights keep the names apart when the animals are seen end on.
	entry.label = worldLabel(entry.spot + Vector3.new(0, 4 * animalScale() + entry.index * 7, 0), 700, Color3.fromRGB(255, 235, 190))
	entry.label.label.TextSize = 14
	entry.label.label.Text = string.format("%s the %s", entry.animal.Name, entry.animal.Kind)
end

local function clearAnimals()
	for _, entry in animalEntries do
		if entry.label then
			removeWorldLabel(entry.label)
		end
	end
	table.clear(animalEntries)
	table.clear(animalMoves)
	crateFolder:ClearAllChildren()
end

-- Hops an animal from one place to another, changing size on the way.
local function hopAnimal(entry, from, to, delay, duration, hops, scaleFrom, scaleTo, onDone)
	local travel = (to - from) * Vector3.new(1, 0, 1)
	table.insert(animalMoves, {
		entry = entry,
		from = from,
		to = to,
		start = os.clock() + delay,
		duration = duration,
		hops = hops,
		scaleFrom = scaleFrom,
		scaleTo = scaleTo,
		facing = if travel.Magnitude > 0.1 then travel.Unit else entry.facing,
		onDone = onDone,
	})
	poseAnimal(entry, from, entry.facing, scaleFrom)
end

local function updateAnimals()
	local now = os.clock()
	for index = #animalMoves, 1, -1 do
		local move = animalMoves[index]
		local a = math.clamp((now - move.start) / move.duration, 0, 1)
		if a >= 1 then
			table.remove(animalMoves, index)
			poseAnimal(move.entry, move.to, move.entry.facing, move.scaleTo)
			if move.onDone then
				move.onDone(move.entry)
			end
		elseif a > 0 then
			-- Size changes only next to the plane: the last stretch going in, the first coming out.
			local s
			if move.scaleTo < move.scaleFrom then
				s = math.clamp((a - 0.65) / 0.35, 0, 1)
			else
				s = math.clamp(a / 0.35, 0, 1)
			end
			local scale = move.scaleFrom + (move.scaleTo - move.scaleFrom) * s
			local bounce = math.abs(math.sin(math.pi * move.hops * a)) * 4 * scale
			poseAnimal(move.entry, move.from:Lerp(move.to, a) + Vector3.new(0, bounce, 0), move.facing, scale)
		end
	end
end

-- With besidePlane they gather next to the parked plane, where the camera can see them;
-- otherwise they wait at the middle of the strip. `from` is "plane" to hop out of the
-- plane, "previous" to hop over from where they stood before, or nil to just appear.
local function placeCrates(stripName, besidePlane, from)
	local previous = {}
	for _, entry in animalEntries do
		previous[entry.index] = entry.spot
	end
	clearAnimals()
	local strip = stripName and stripsByName[stripName]
	if not strip then
		return
	end
	-- A parked plane always ends up facing its next destination, and the animals stand on
	-- its right, where the camera sees them clear of the minimap. So they wait on the side
	-- that will be the plane's right once it faces the drop-off, and never have to cross the runway.
	local yaw
	if besidePlane then
		yaw = state.parkYaw -- the plane may still be turning, so use where it will end up
	else
		local onward = stripsByName[mission.request.Dropoff].Center - strip.Center
		yaw = if FlightModel.forward(strip.Yaw):Dot(onward) >= 0 then strip.Yaw else strip.Yaw + math.pi
	end
	local fwd = FlightModel.forward(yaw)
	local side = FlightModel.right(yaw)
	local planeSpot = Vector3.new(state.parkPos.X, strip.Center.Y + 5, state.parkPos.Z)
	for index, animal in mission.animals do
		local spot
		if besidePlane then
			-- Fanned out, the nearest one widest, so none hides behind another from the cockpit.
			local fan = (#mission.animals - index) * 5.5 * animalScale()
			spot = planeSpot + side * (strip.Width / 2 + 6 + fan) + fwd * (14 + index * 16)
		else
			local offset = side * (strip.Width / 2 + 14) + fwd * ((index - (#mission.animals + 1) / 2) * 12)
			spot = strip.Center + offset + Vector3.new(0, 5, 0)
		end
		local template = animalModels and animalModels:FindFirstChild(animal.Kind)
		local instance
		if template then
			instance = template:Clone()
			instance.Name = animal.Name
			instance.Parent = crateFolder
		else
			instance = new("Part", {
				Name = animal.Name,
				Color = Color3.fromRGB(200, 160, 90),
				Material = Enum.Material.WoodPlanks,
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
			}, crateFolder)
		end
		-- Standing still they face the runway.
		local entry = { instance = instance, isModel = template ~= nil, animal = animal, index = index, spot = spot, facing = -side }
		table.insert(animalEntries, entry)
		if from == "plane" then
			hopAnimal(entry, planeSpot, spot, (index - 1) * 0.3, 0.9, 3, TINY, 1, labelAnimal)
		elseif from == "previous" and previous[index] then
			-- A steady pace, however far they have to come.
			local distance = (spot - previous[index]).Magnitude
			local duration = math.clamp(distance / 30, 0.6, 2.5)
			hopAnimal(entry, previous[index], spot, (index - 1) * 0.15, duration, math.max(2, math.round(distance / 10)), 1, 1, labelAnimal)
		else
			poseAnimal(entry, spot, entry.facing, 1)
			labelAnimal(entry)
		end
	end
end

-- Sends the waiting animals hopping into the parked plane.
local function boardAnimals()
	local planeSpot = Vector3.new(state.pos.X, 5, state.pos.Z)
	for _, entry in animalEntries do
		if entry.label then
			removeWorldLabel(entry.label)
			entry.label = nil
		end
		planeSpot = Vector3.new(planeSpot.X, entry.spot.Y, planeSpot.Z)
		hopAnimal(entry, entry.spot, planeSpot, (entry.index - 1) * 0.3, 0.9, 3, 1, TINY, function(done)
			done.instance:Destroy()
		end)
	end
	loadingUntil = os.clock() + (#animalEntries - 1) * 0.3 + 0.9
	table.clear(animalEntries)
end

-- The plane starts parked at the first strip. Until a request is accepted there is no
-- mission, only the board.
weather = FlightModel.calmWeather()
state = FlightModel.new(Config, weather)
local requests = {}

local function idleMission()
	return { phase = "board", animals = {}, cargo = 0, elapsed = 0, rough = 0, started = false, done = false }
end
mission = idleMission()

-- Where the plane is headed: the pickup until the animals are aboard, then the drop-off.
local function targetStrip()
	local request = mission.request
	if not request or mission.done then
		return nil
	end
	return stripsByName[if mission.phase == "outbound" then request.Pickup else request.Dropoff]
end

local function timeBonus()
	return if mission.request then Requests.timeBonus(mission.request, mission.elapsed) else 0
end

local function say(text, seconds)
	messageText.Text = text
	messageUntil = os.clock() + (seconds or 4)
end

local function drawStorm()
	stormFolder:ClearAllChildren()
	for _, disc in stormDiscs do
		disc:Destroy()
	end
	table.clear(stormDiscs)
	for _, cell in weather.cells do
		new("Part", {
			Name = "Cell",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(400, cell.Radius * 2, cell.Radius * 2),
			CFrame = CFrame.new(cell.Center + Vector3.new(0, 200, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = Color3.fromRGB(50, 50, 60),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.5,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}, stormFolder)
		local disc = mapDisc(cell.Center, cell.Radius, Color3.fromRGB(105, 110, 130), 0)
		disc.ZIndex = 4
		table.insert(stormDiscs, disc)
	end
	for _, streak in streaks do
		streak.pos = nil
	end
end

-- Ends the mission. The result panel waits for `delay` seconds first, so the animals
-- can be seen arriving before it covers them.
local resultShowAt = nil
local function finish(title, payout, detail, delay)
	mission.done = true
	coins += payout
	resultPanel.Text = string.format("%s\n\n%s\nPayout: %d coins\nTime: %d s", title, detail, payout, mission.elapsed)
	resultShowAt = os.clock() + (delay or 0)
end

-- The landing assist only takes the plane at strips the pilot means to land at: the
-- mission's destination always, any other strip once Land is pressed on its approach.
local function armDestination()
	state.armed = { [targetStrip().Name] = true }
end

-- Lines the parked plane up with the runway, facing the way that leads towards a
-- point, or with none, the way it is already most nearly facing.
local function faceAlongRunway(toward)
	local strip = stripsByName[state.strip]
	local direction = if toward then toward - state.pos else FlightModel.forward(state.yaw)
	state.parkYaw = if FlightModel.forward(strip.Yaw):Dot(direction) >= 0 then strip.Yaw else strip.Yaw + math.pi
end

-- Takes a request off the board and makes it the mission.
local function acceptRequest(index)
	local request = if typeof(index) == "number" then requests[index] else nil
	if mission.phase ~= "board" or not request then
		return
	end
	if request.Reason.StormBurn then
		weather = { wind = weather.wind, cells = weather.cells, burnFactor = request.Reason.StormBurn }
		state.weather = weather
	end
	mission = idleMission()
	mission.phase = "outbound"
	mission.request = request
	mission.words = Requests.describe(Config, request)
	mission.animals = request.Animals
	boardPanel.Visible = false
	GuiService.SelectedObject = nil

	faceAlongRunway(stripsByName[request.Pickup].Center)

	placeCrates(request.Pickup)
	say(string.format("%s %s waiting at %s. Take off when you are ready.", animalNames(), if #mission.animals > 1 then "are" else "is", town(request.Pickup)), 8)
end

local function withCommas(number)
	local text = tostring(math.round(number))
	local count
	repeat
		text, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
	until count == 0
	return text
end

-- One card on the board. Heights are fixed so that every card lines up.
local function boardCard(index, request)
	local words = Requests.describe(Config, request)
	local reason = request.Reason
	local card = new("TextButton", {
		Name = "Card" .. index,
		Size = UDim2.new(1 / Config.RequestCount, -8, 1, 0),
		BackgroundColor3 = Color3.fromRGB(38, 46, 62),
		Text = "",
		LayoutOrder = index,
		ZIndex = 9,
	}, boardCards)
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, card)
	new("UISizeConstraint", { MaxSize = Vector2.new(320, math.huge) }, card)
	local body = new("Frame", {
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.new(1, -20, 1, -56),
		BackgroundTransparency = 1,
		ZIndex = 10,
	}, card)
	new("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, body)
	local order = 0
	local function line(text, font, size, height, color)
		order += 1
		return new("TextLabel", {
			Size = UDim2.new(1, 0, 0, height),
			BackgroundTransparency = 1,
			Font = font,
			TextSize = size,
			TextColor3 = color,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = text,
			LayoutOrder = order,
			ZIndex = 10,
		}, body)
	end
	local white = Color3.new(1, 1, 1)
	local soft = Color3.fromRGB(200, 208, 222)
	local tag = line(reason.Label, Enum.Font.GothamBold, 12, 22, white)
	tag.BackgroundTransparency = 0
	tag.BackgroundColor3 = reason.Color
	tag.TextXAlignment = Enum.TextXAlignment.Center
	tag.TextYAlignment = Enum.TextYAlignment.Center
	new("UICorner", { CornerRadius = UDim.new(0, 6) }, tag)
	line(string.format("%s to %s", town(request.Pickup), town(request.Dropoff)), Enum.Font.GothamBold, 15, 36, white)
	line("From " .. words.shelter, Enum.Font.GothamMedium, 12, 16, soft)
	local animals = {}
	for _, animal in request.Animals do
		table.insert(animals, string.format("%s the %s", animal.Name, animal.Kind))
	end
	line(table.concat(animals, "\n"), Enum.Font.GothamBold, 13, 48, Color3.fromRGB(255, 235, 190))
	line(words.why, Enum.Font.GothamMedium, 13, 64, white)
	local sky
	if not request.Stormy then
		sky = "The direct route is clear."
	elseif reason.StormBurn then
		sky = "A fierce storm is on the direct route."
	else
		sky = "The storm is on the direct route."
	end
	line(string.format("%s studs. %s", withCommas(request.Distance), sky), Enum.Font.GothamMedium, 12, 30, soft)
	line(string.format("Pays %d, up to +%d for speed", reason.Base, reason.BonusMax), Enum.Font.GothamBold, 13, 32, Color3.fromRGB(255, 220, 80))
	local accept = new("TextLabel", {
		Name = "Accept",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -20, 0, 34),
		BackgroundColor3 = Color3.fromRGB(50, 140, 80),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = white,
		Text = "Accept",
		ZIndex = 10,
	}, card)
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, accept)
	card.Activated:Connect(function()
		acceptRequest(index)
	end)
	return card
end

-- Rolls the day's weather and a fresh set of requests for wherever the plane is parked,
-- and shows them. The DebugSeed player attribute forces the roll, for tests.
local function openBoard()
	local seed = player:GetAttribute("DebugSeed") or seedRandom:NextInteger(1, 1000000)
	local rng = Random.new(seed)
	weather = FlightModel.rollWeather(Config, rng)
	state.weather = weather
	requests = Requests.roll(Config, rng, state.strip, weather)
	mission = idleMission()
	player:SetAttribute("WeatherSeed", seed)
	drawStorm()
	clearAnimals()
	resultShowAt = nil
	resultPanel.Visible = false

	for _, child in boardCards:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local summary = {}
	local first
	for index, request in requests do
		local card = boardCard(index, request)
		first = first or card
		table.insert(summary, string.format("%s:%s>%s", request.Reason.Key, request.Pickup, request.Dropoff))
	end
	player:SetAttribute("Requests", table.concat(summary, ";"))
	boardPanel.Visible = true
	-- With a gamepad, start with the first card selected so the stick can move between them.
	if first and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = first
	end
end

-- Says whether the wind helps or hinders a flight from one strip to another.
local function windNote(fromName, toName)
	local leg = stripsByName[toName].Center - stripsByName[fromName].Center
	local along = weather.wind:Dot(Vector3.new(leg.X, 0, leg.Z).Unit)
	if along < -5 then
		return " It is a headwind all the way."
	elseif along > 5 then
		return " The wind is behind you."
	end
	return ""
end

local function doAction()
	if state.mode == "flying" then
		local approach = FlightModel.approach(state, Config, 1500)
		if approach and not state.armed[approach.strip.Name] then
			state.armed[approach.strip.Name] = true
			say(string.format("Landing at %s. Line up with the gates.", approach.strip.Town), 4)
		end
		return
	end
	if state.mode ~= "parked" or mission.phase == "board" then
		return -- on the board a request is chosen by its card, not with this button
	end
	local request = mission.request
	if mission.done then
		openBoard()
	elseif state.strip == request.Pickup and mission.phase == "outbound" then
		mission.cargo = #mission.animals
		mission.phase = "deliver"
		boardAnimals()
		say(string.format("%s %s aboard. Fly to %s.%s", animalNames(), if #mission.animals > 1 then "are" else "is", town(request.Dropoff), windNote(request.Pickup, request.Dropoff)), 6)
	elseif os.clock() < loadingUntil then
		return -- the animals are still hopping aboard
	elseif FlightModel.takeoff(state) then
		mission.started = true
		armDestination()
	end
end

actAction.Pressed:Connect(doAction)
player:GetAttributeChangedSignal("DebugAct"):Connect(doAction)
-- Test hook: setting DebugPick to a card's number accepts that request.
player:GetAttributeChangedSignal("DebugPick"):Connect(function()
	acceptRequest(player:GetAttribute("DebugPick"))
end)

-- The plane has stopped at a strip. At the pickup the animals come over to be loaded;
-- at the drop-off with them aboard, the request is complete. Returns false anywhere else.
local function arrive(stripName, touchdown)
	local request = mission.request
	if stripName == request.Dropoff and mission.phase == "deliver" then
		local payout, bonus, penalty = Requests.payout(Config, request, mission.elapsed, mission.rough)
		placeCrates(stripName, true, "plane")
		say(touchdown .. " " .. mission.words.done, Config.ReunionSeconds)
		finish("Delivered to " .. town(stripName), payout, string.format("%s\nTime bonus %d, rough landings -%d.", mission.words.done, bonus, penalty), Config.ReunionSeconds)
		return true
	elseif stripName == request.Pickup and mission.phase == "outbound" then
		placeCrates(stripName, true, "previous")
		say(string.format("%s %s waiting: load %s.", touchdown, if #mission.animals > 1 then "The animals are" else animalNames() .. " is", if #mission.animals > 1 then "them" else "up"), 6)
		return true
	end
	return false
end

local function handleEvent(event)
	local request = mission.request
	if event.name == "captured" then
		-- Tell the flight model where the plane goes next, so it parks facing that way.
		-- At the drop-off with the animals aboard there is nowhere next, and it turns round.
		local onward = nil
		if mission.phase == "outbound" and event.strip ~= request.Pickup then
			onward = request.Pickup
		elseif event.strip ~= request.Dropoff then
			onward = request.Dropoff
		end
		state.destination = if onward then stripsByName[onward].Center else nil
		say(if event.smooth then "On the path. Landing assist has it." else "Off the path. Landing assist has it, but it will be rough.", 4)
	elseif event.name == "landed" then
		local touchdown = "Smooth landing."
		if not event.smooth then
			mission.rough += 1
			touchdown = string.format("Rough landing: -%d coins.", Config.RoughLandingPenalty)
		end
		if not arrive(event.strip, touchdown) then
			say(string.format("%s Refuelling at %s. Take off when the tank is full.", touchdown, town(event.strip)), 6)
		end
	elseif event.name == "fuelOut" then
		say(string.format("Out of fuel. Gliding to %s.", town(event.strip)), 6)
	elseif event.name == "glidedIn" then
		local where = town(event.strip)
		local target = targetStrip()
		if target and target.Name == event.strip then
			-- It ran dry but reached the strip it was making for: that counts as arriving,
			-- as a rough landing.
			mission.rough += 1
			faceAlongRunway(if mission.phase == "outbound" then stripsByName[request.Dropoff].Center else nil)
			arrive(event.strip, string.format("Out of fuel, but you glided in: -%d coins.", Config.RoughLandingPenalty))
		elseif mission.cargo > 0 then
			local safe = string.format("%s %s safe at %s.", animalNames(), if #mission.animals > 1 then "are" else "is", where)
			placeCrates(event.strip, true, "plane")
			say(safe, Config.ReunionSeconds)
			finish("Out of fuel: glided to " .. where, Config.FuelOutPayoutWithCargo, safe .. "\nReduced payout.", Config.ReunionSeconds)
		else
			finish("Out of fuel: glided to " .. where, Config.FuelOutPayoutEmpty, "You glided in before reaching the animals.")
		end
	end
end

---------------------------------------------------------------------------
-- Frame update
---------------------------------------------------------------------------

local camera = workspace.CurrentCamera
local camYaw = state.yaw
local attributeTimer = 0
local shakeRandom = Random.new()

local function updateHud(input)
	local fuelFraction = state.fuel / Config.FuelCapacity
	fuelFill.Size = UDim2.fromScale(fuelFraction, 1)
	fuelFill.BackgroundColor3 = if fuelFraction > 0.35 then Color3.fromRGB(70, 190, 100) elseif fuelFraction > 0.15 then Color3.fromRGB(220, 170, 50) else Color3.fromRGB(210, 70, 60)
	fuelText.Text = string.format("FUEL %d s", math.ceil(state.fuel))

	local target = targetStrip()
	local eta = 0
	if target then
		local toTarget = target.Center - state.pos
		local distance = FlightModel.flatDistance(target.Center, state.pos)
		-- Time to the target at cruise speed, allowing for the wind along that line.
		local windAlong = if distance > 1 then weather.wind:Dot(Vector3.new(toTarget.X, 0, toTarget.Z).Unit) else 0
		eta = distance / math.max(20, Config.CruiseSpeed + windAlong)
		targetText.Text = string.format("%s: %d studs, about %d s", target.Town:upper(), distance, eta)
	else
		targetText.Text = ""
	end

	if state.mode == "flying" and target then
		local endurance = state.fuel -- seconds at cruise in clear air, like the estimate
		if state.inStorm then
			warnText.Text = string.format("IN THE STORM: slower, and burning fuel %s times as fast", tostring(weather.burnFactor or Config.Storm.BurnFactor))
			warnText.TextColor3 = Color3.fromRGB(255, 200, 90)
		elseif eta > endurance then
			local nearest = FlightModel.nearestStrip(Config, state.pos)
			warnText.Text = string.format("NOT ENOUGH FUEL FOR %s. Nearest strip: %s", target.Town:upper(), nearest.Town)
			warnText.TextColor3 = Color3.fromRGB(255, 110, 100)
		elseif state.boosting then
			warnText.Text = "BOOST: burning fuel faster"
			warnText.TextColor3 = Color3.fromRGB(255, 200, 90)
		else
			warnText.Text = ""
		end
	else
		warnText.Text = ""
	end

	local approach = if state.mode == "flying" then FlightModel.approach(state, Config, 1500) else nil
	if not approach then
		approachText.Text = ""
		lightGates(nil)
	elseif not state.armed[approach.strip.Name] then
		approachText.Text = string.format("%s is ahead: press Land to stop there", approach.strip.Town)
		approachText.TextColor3 = Color3.new(1, 1, 1)
		lightGates(nil)
	elseif state.pos.Y > Config.CaptureMaxAlt then
		approachText.Text = string.format("%s approach: too high to land, descend", approach.strip.Town)
		approachText.TextColor3 = Color3.fromRGB(255, 200, 90)
		lightGates(nil)
	elseif approach.aligned then
		approachText.Text = string.format("%s approach: LINED UP", approach.strip.Town)
		approachText.TextColor3 = Color3.fromRGB(120, 240, 140)
		lightGates(gateSets[approach.strip.Name][approach.sign])
	else
		local hint
		if math.abs(approach.lateral) >= Config.SmoothHalfWidth then
			hint = if approach.lateral > 0 then "the path is to your left" else "the path is to your right"
		else
			hint = if approach.angle > 0 then "turn right to face the runway" else "turn left to face the runway"
		end
		approachText.Text = string.format("%s approach: %s", approach.strip.Town, hint)
		approachText.TextColor3 = Color3.fromRGB(255, 200, 90)
		lightGates(nil)
	end

	if os.clock() > messageUntil then
		messageText.Text = ""
	end
	if resultShowAt and os.clock() >= resultShowAt then
		resultShowAt = nil
		resultPanel.Visible = true
	end

	local cargoLine = ""
	if mission.request and not mission.done then
		cargoLine = if mission.cargo > 0 then "Aboard: " .. animalNames() elseif mission.phase == "outbound" then "Waiting: " .. animalNames() else ""
	end
	statusText.Text = string.format("Coins %d\nTime %d s, bonus %d\nWind %d, blowing north\n%s", coins, mission.elapsed, timeBonus(), -weather.wind.Z, cargoLine)

	for name, label in markers do
		local strip = stripsByName[name]
		label.Text = string.format("%s\n%d", strip.Town, FlightModel.flatDistance(strip.Center, state.pos))
		label.TextColor3 = if strip == target then Color3.fromRGB(255, 220, 80) else Color3.new(1, 1, 1)
	end

	for _, entry in worldLabels do
		local point, onScreen = camera:WorldToViewportPoint(entry.position)
		local visible = onScreen and (entry.position - camera.CFrame.Position).Magnitude < entry.maxDistance
		if entry.hideWhenParked and state.mode == "parked" then
			visible = false
		end
		entry.label.Visible = visible
		if visible then
			entry.label.Position = UDim2.fromOffset(point.X, point.Y)
		end
	end

	mapPlane.Position = mapPoint(state.pos)
	mapPlane.Rotation = -math.deg(state.yaw)
	rangeRing.Position = mapPoint(state.pos)
	local rangePixels = state.fuel * Config.CruiseSpeed * 2 * mapScale
	rangeRing.Size = UDim2.fromOffset(rangePixels, rangePixels)

	boostButton.Visible = state.mode == "flying"
	boostButton.BackgroundTransparency = if input.boost then 0 else 0.35
	local landOffer = if approach and not state.armed[approach.strip.Name] then approach.strip.Town else nil
	actButton.Visible = (state.mode == "parked" and mission.phase ~= "board") or landOffer ~= nil
	if landOffer then
		actButton.Text = "Land at " .. landOffer
	elseif mission.done then
		actButton.Text = "See requests"
	elseif mission.request and state.strip == mission.request.Pickup and mission.phase == "outbound" then
		actButton.Text = "Load animals"
	else
		actButton.Text = "Take off"
	end
end

local streakRandom = Random.new()
local function updateStreaks(dt)
	local flying = state.mode == "flying"
	local airVel = if flying then state.vel - weather.wind else state.vel
	local speed = airVel.Magnitude
	if state.mode == "parked" or speed < 30 then
		for _, streak in streaks do
			streak.part.Transparency = 1
			streak.pos = nil
		end
		return
	end
	local dir = airVel.Unit
	local side = dir:Cross(Vector3.yAxis).Unit
	local drift = if flying then weather.wind * dt else Vector3.zero
	for _, streak in streaks do
		local rel = if streak.pos then streak.pos + drift - state.pos else nil
		if not rel or rel:Dot(dir) < -60 or rel.Magnitude > 280 then
			rel = dir * streakRandom:NextNumber(if rel then 180 else 40, 260)
				+ side * streakRandom:NextNumber(-80, 80)
				+ Vector3.new(0, streakRandom:NextNumber(-30, 40), 0)
		end
		streak.pos = state.pos + rel
		streak.part.Size = Vector3.new(0.25, 0.25, 3 + speed * 0.1)
		streak.part.CFrame = CFrame.lookAt(streak.pos, streak.pos + dir)
		streak.part.Transparency = if state.boosting then 0.3 else 0.65
	end
end

local function updateSound(dt)
	local blend = math.min(1, 3 * dt)
	if engineSound then
		local volume = if state.mode == "gliding" then 0 elseif state.mode == "parked" then 0.15 else 0.4
		engineSound.Volume += (volume - engineSound.Volume) * blend
		engineSound.PlaybackSpeed = 0.7 + 0.5 * state.speed / Config.CruiseSpeed
	end
	if stormSound then
		local volume = if state.inStorm then 0.6 elseif state.mode == "gliding" then 0.25 else 0
		stormSound.Volume += (volume - stormSound.Volume) * blend
	end
end

RunService:BindToRenderStep("RescueFlight", Enum.RenderPriority.Camera.Value + 1, function(dt)
	dt = math.min(dt, 0.1)
	local input = readInput()
	FlightModel.step(state, input, dt, Config)

	if mission.started and not mission.done and state.mode ~= "parked" then
		mission.elapsed += dt
	end
	if #state.events > 0 then
		local events = state.events
		state.events = {}
		for _, event in events do
			handleEvent(event)
		end
	end

	local planeCFrame = FlightModel.cframe(state)
	for _, entry in planeParts do
		entry.part.CFrame = planeCFrame * entry.offset
	end
	updateStreaks(dt)
	updateAnimals()
	updateSound(dt)

	camYaw += FlightModel.angleDiff(state.yaw, camYaw) * math.min(1, 4 * dt)
	local back = FlightModel.forward(camYaw)
	local camPos = state.pos - back * 48 + Vector3.new(0, 16, 0)
	if state.inStorm then
		camPos += Vector3.new(shakeRandom:NextNumber(-1, 1), shakeRandom:NextNumber(-1, 1), shakeRandom:NextNumber(-1, 1)) * 0.6
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(camPos, state.pos + back * 25)
	camera.FieldOfView = camera.FieldOfView + ((if state.boosting then 80 else 70) - camera.FieldOfView) * math.min(1, 3 * dt)

	updateHud(input)

	attributeTimer += dt
	if attributeTimer > 0.1 then
		attributeTimer = 0
		player:SetAttribute("Mode", state.mode)
		player:SetAttribute("Fuel", state.fuel)
		player:SetAttribute("Phase", mission.phase)
		player:SetAttribute("Strip", state.strip or "")
		player:SetAttribute("Pos", state.pos)
		player:SetAttribute("Yaw", state.yaw)
		player:SetAttribute("Coins", coins)
		player:SetAttribute("Done", mission.done)
		player:SetAttribute("Board", mission.phase == "board")
		player:SetAttribute("Pickup", if mission.request then mission.request.Pickup else "")
		player:SetAttribute("Dropoff", if mission.request then mission.request.Dropoff else "")
		player:SetAttribute("Reason", if mission.request then mission.request.Reason.Key else "")
	end
end)

openBoard()
