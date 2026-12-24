-- Grey-box flight prototype: plane, camera, controls, HUD and one mission.
-- Everything here is local to the player; nothing is replicated yet.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("RescueFlight")
local Config = require(shared:WaitForChild("Config"))
local FlightModel = require(shared:WaitForChild("FlightModel"))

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

local markers = {}
for _, strip in Config.Strips do
	local anchor = new("Part", {
		Name = strip.Name .. "Marker",
		Size = Vector3.one,
		Position = strip.Center + Vector3.new(0, 70, 0),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
	}, world)
	local board = new("BillboardGui", {
		Size = UDim2.fromOffset(150, 44),
		AlwaysOnTop = true,
		MaxDistance = math.huge,
	}, anchor)
	markers[strip.Name] = new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.4,
		Text = strip.Name,
	}, board)
end

---------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------

local gui = new("ScreenGui", {
	Name = "FlightHud",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
}, player:WaitForChild("PlayerGui"))

local steerPad = new("TextButton", {
	Name = "SteerPad",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 1,
}, gui)

local stickRing = new("Frame", {
	Size = UDim2.fromOffset(STICK_RADIUS * 2, STICK_RADIUS * 2),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.85,
	Visible = false,
	ZIndex = 2,
}, gui)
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
local messageText = readout(134, 18)

local statusText = new("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 56),
	Size = UDim2.fromOffset(240, 70),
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

mapDisc(Config.Storm.Center, Config.Storm.Radius, Color3.fromRGB(130, 130, 150), 0.3)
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
	Size = UDim2.fromOffset(380, 190),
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
		local inset = GuiService:GetGuiInset()
		stickRing.Position = UDim2.fromOffset(dragOrigin.X + inset.X, dragOrigin.Y + inset.Y)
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

local state = FlightModel.new(Config)
local mission = { phase = "outbound", cargo = 0, elapsed = 0, rough = 0, started = false, done = false }
local coins = 0
local messageUntil = 0

local function say(text, seconds)
	messageText.Text = text
	messageUntil = os.clock() + (seconds or 4)
end

local function finish(title, payout, detail)
	mission.done = true
	coins += payout
	resultPanel.Text = string.format("%s\n\n%s\nPayout: %d coins\nTime: %d s", title, detail, payout, mission.elapsed)
	resultPanel.Visible = true
end

local function doAction()
	if state.mode ~= "parked" then
		return
	end
	if mission.done then
		state = FlightModel.new(Config)
		mission = { phase = "outbound", cargo = 0, elapsed = 0, rough = 0, started = false, done = false }
		resultPanel.Visible = false
		say("New mission: fly to Remote and bring the animals home.", 5)
	elseif state.strip == "Remote" and mission.phase == "outbound" then
		mission.cargo = Config.CargoCount
		mission.phase = "return"
		say(string.format("%d animals loaded. Fly them home.", mission.cargo), 5)
	elseif FlightModel.takeoff(state) then
		mission.started = true
	end
end

actAction.Pressed:Connect(doAction)
player:GetAttributeChangedSignal("DebugAct"):Connect(doAction)

local function handleEvent(event)
	if event.name == "captured" then
		say(if event.smooth then "On the path. Landing assist has it." else "Off the path. Landing assist has it, but it will be rough.", 4)
	elseif event.name == "landed" then
		if not event.smooth then
			mission.rough += 1
			say(string.format("Rough landing: -%d coins. The animals are fine.", Config.RoughLandingPenalty), 5)
		else
			say("Smooth landing.", 3)
		end
		if event.strip == "Home" and mission.phase == "return" then
			local bonus = math.clamp(math.floor(Config.TimeBonusPar - mission.elapsed), 0, Config.TimeBonusMax)
			local penalty = mission.rough * Config.RoughLandingPenalty
			local payout = math.max(0, Config.BasePayout + bonus - penalty)
			finish("Rescue complete", payout, string.format("%d animals home. Time bonus %d, rough landings -%d.", mission.cargo, bonus, penalty))
		end
	elseif event.name == "fuelOut" then
		say(string.format("Out of fuel. Gliding to %s.", event.strip), 6)
	elseif event.name == "glidedIn" then
		if mission.cargo > 0 then
			finish((if event.strip == "Home" then "Out of fuel: glided home" else "Diverted: out of fuel"), Config.FuelOutPayoutWithCargo, string.format("The animals are safe at %s. Reduced payout.", event.strip))
		else
			finish((if event.strip == "Home" then "Out of fuel: glided home" else "Diverted: out of fuel"), Config.FuelOutPayoutEmpty, string.format("You glided in to %s before reaching the animals.", event.strip))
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

	local target = stripsByName[if mission.phase == "outbound" then "Remote" else "Home"]
	local toTarget = target.Center - state.pos
	local distance = FlightModel.flatDistance(target.Center, state.pos)
	local closing = if distance > 1 then state.vel:Dot(Vector3.new(toTarget.X, 0, toTarget.Z).Unit) else 0
	local eta = distance / (if closing > 20 then closing else Config.CruiseSpeed)
	targetText.Text = string.format("%s: %d studs, about %d s", target.Name:upper(), distance, eta)

	if state.mode == "flying" then
		local burn = (if state.boosting then Config.BoostBurn else 1) * (if state.inStorm then Config.Storm.BurnFactor else 1)
		local endurance = state.fuel / burn
		if state.inStorm then
			warnText.Text = "IN THE STORM: slower, and burning fuel twice as fast"
			warnText.TextColor3 = Color3.fromRGB(255, 200, 90)
		elseif eta > endurance then
			local nearest = FlightModel.nearestStrip(Config, state.pos)
			warnText.Text = string.format("NOT ENOUGH FUEL FOR %s. Nearest strip: %s", target.Name:upper(), nearest.Name)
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

	if os.clock() > messageUntil then
		messageText.Text = ""
	end

	statusText.Text = string.format("Coins %d\nAnimals aboard %d\nWind %d from the %s", coins, mission.cargo, Config.Wind.Magnitude, if Config.Wind.Z < 0 then "home side" else "remote side")

	for name, label in markers do
		local strip = stripsByName[name]
		label.Text = string.format("%s\n%d", name, FlightModel.flatDistance(strip.Center, state.pos))
		label.TextColor3 = if strip == target then Color3.fromRGB(255, 220, 80) else Color3.new(1, 1, 1)
	end

	mapPlane.Position = mapPoint(state.pos)
	mapPlane.Rotation = -math.deg(state.yaw)
	rangeRing.Position = mapPoint(state.pos)
	local rangePixels = state.fuel * Config.CruiseSpeed * 2 * mapScale
	rangeRing.Size = UDim2.fromOffset(rangePixels, rangePixels)

	boostButton.Visible = state.mode == "flying"
	boostButton.BackgroundTransparency = if input.boost then 0 else 0.35
	actButton.Visible = state.mode == "parked"
	if mission.done then
		actButton.Text = "Fly again"
	elseif state.strip == "Remote" and mission.phase == "outbound" then
		actButton.Text = "Load animals"
	else
		actButton.Text = "Take off"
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
	end
end)

say("Take off, fly to Remote, load the animals and bring them home.", 8)
