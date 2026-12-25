-- Grey-box flight prototype: plane, camera, controls, HUD, the request board and the
-- flight each request sends the pilot on.
-- Everything here is local to the player; nothing is replicated yet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("RescueFlight")
local Config = require(shared:WaitForChild("Config"))
local FlightModel = require(shared:WaitForChild("FlightModel"))
local Requests = require(shared:WaitForChild("Requests"))
local Logbook = require(shared:WaitForChild("Logbook"))
local PlaneModels = require(shared:WaitForChild("PlaneModels"))
local ShelterStaff = require(shared:WaitForChild("ShelterStaff"))

local context = ReplicatedStorage:WaitForChild("Inputs"):WaitForChild("FlightContext")
local steerAction = context:WaitForChild("Steer")
local boostAction = context:WaitForChild("Boost")
local actAction = context:WaitForChild("Act")
local treatAction = context:WaitForChild("Treat")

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
-- Plane
---------------------------------------------------------------------------

local world = new("Folder", { Name = "LocalFlight" }, workspace)
local planeParts = {}
local propAngle, propSpeed = 0, 0

-- The plane being flown, one of Config.Planes, and the flight settings with its speeds.
local plane = Config.Planes[1]
local flightCfg = setmetatable({}, { __index = Config })

-- Swaps the model and the speeds for those of a plane.
local function buildPlane(to)
	plane = to
	flightCfg.CruiseSpeed = plane.CruiseSpeed
	flightCfg.BoostSpeed = plane.BoostSpeed
	for _, entry in planeParts do
		entry.part:Destroy()
	end
	planeParts = PlaneModels.build(plane.Key, world, ReplicatedStorage.RescueFlight:FindFirstChild("PlaneMeshes"))
end
buildPlane(plane)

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

-- One-shot effects, by their name in Config.Sounds. Each has one player, made at the
-- start so it has loaded by the time it is wanted; playing it again starts it over.
local effects = {}
local soundFlags = {}
for name, asset in Config.Sounds do
	if name ~= "Engine" and name ~= "Storm" and asset ~= "" then
		local audio = new("AudioPlayer", { Name = name, Asset = asset, Volume = 0.5 }, world)
		new("Wire", { SourceInstance = audio, TargetInstance = audioOut }, audio)
		effects[name] = audio
	end
end
local function playSound(name, volume, speed)
	local audio = effects[name]
	if not audio then
		return
	end
	audio.Volume = volume or 0.5
	audio.PlaybackSpeed = speed or 1
	audio.TimePosition = 0
	audio:Play()
end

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

-- The title screen, the hangar showroom and the cockpit view. While the title or the
-- hangar is up the HUD is switched off, and what they show sits in a layer of its own.
local views = { splash = false, hangar = false, inside = false, weight = 0, near = 0 }
views.gui = new("ScreenGui", {
	Name = "FlightMenus",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 2,
}, player:WaitForChild("PlayerGui"))
views.scale = new("UIScale", {}, views.gui)

-- The HUD is laid out in pixels for a desktop window; shrink it on short screens.
local hudScale = new("UIScale", {}, gui)
local function fitHud()
	hudScale.Scale = math.clamp(workspace.CurrentCamera.ViewportSize.Y / 450, 0.75, 1)
	views.scale.Scale = hudScale.Scale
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
local labelQueue = {} -- the labels on screen this frame, while they are being placed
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
	entry.height = 38 -- two lines
	markers[strip.Name] = entry.label
end

-- One look for every menu: deep navy panels with a soft-lit header and a thin edge,
-- cards outlined in the colour of what they are about, and buttons with a little depth.
local THEME = {
	Panel = Color3.fromRGB(16, 24, 38),
	Header = Color3.fromRGB(44, 66, 104),
	Edge = Color3.fromRGB(120, 160, 210),
	CardEdge = Color3.fromRGB(78, 92, 120),
	Gold = Color3.fromRGB(255, 205, 90),
}
local function stylePanel(panel)
	panel.BackgroundColor3 = THEME.Panel
	new("UIStroke", { Color = THEME.Edge, Thickness = 1.5, Transparency = 0.45 }, panel)
	local header = new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 64),
		BackgroundColor3 = THEME.Header,
		BorderSizePixel = 0,
		ZIndex = panel.ZIndex,
	}, panel)
	new("UICorner", { CornerRadius = UDim.new(0, 14) }, header)
	new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
	}, header)
end
local function styleCard(card, accent)
	new("UIStroke", {
		Color = if accent then accent:Lerp(Color3.new(1, 1, 1), 0.25) else THEME.CardEdge,
		Thickness = 1.5,
		Transparency = 0.25,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, card)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 204, 226)),
	}, card)
end
local function styleButton(b)
	new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1, Transparency = 0.7, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 210, 220)),
	}, b)
end
-- A small picture for each kind of animal, for the request cards.
local function kindIcon(kind)
	if kind:find("cat") or kind:find("kitten") then
		return "\u{1F408}"
	elseif kind:find("rabbit") then
		return "\u{1F407}"
	end
	return "\u{1F415}"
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
	styleButton(b)
	return b
end

local boostButton = button("BoostButton", "BOOST", UDim2.new(1, -90, 1, -90), UDim2.fromOffset(120, 120), Color3.fromRGB(200, 110, 40))
boostButton:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
local treatButton = button("TreatButton", "TREAT", UDim2.new(1, -90, 1, -215), UDim2.fromOffset(96, 96), Color3.fromRGB(150, 100, 170))
treatButton:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
treatButton.TextSize = 16
treatButton.Visible = false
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
-- The lines under the fuel bar stack in a narrow column and wrap, so that a long
-- warning never runs into the status lines on the right.
local readoutColumn = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 82),
	Size = UDim2.fromOffset(300, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	ZIndex = 4,
}, gui)
new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, readoutColumn)
local function columnReadout(order, size)
	local label = readout(0, size)
	label.AnchorPoint = Vector2.zero
	label.Position = UDim2.new()
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.LayoutOrder = order
	label.Parent = readoutColumn
	return label
end
local targetText = columnReadout(1, 16)
local warnText = columnReadout(2, 17)
local approachText = columnReadout(3, 17)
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
	Size = UDim2.fromOffset(250, 140),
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

-- Panels fade in, rising a little into place, and fade out again. Each is a
-- CanvasGroup, so everything on it fades as one. `shown` is what the rest of the script
-- asks: a panel that is still fading out already counts as closed. With the device's
-- reduced-motion setting on, panels appear and go at once.
local shown = {}
local panelHome = {}
local panelTween = {}
local PANEL_FADE = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PANEL_RISE = 14
local function showPanel(panel, visible)
	if (shown[panel] == true) == visible then
		return
	end
	shown[panel] = visible
	local home = panelHome[panel]
	if not home then
		home = panel.Position
		panelHome[panel] = home
	end
	if panelTween[panel] then
		panelTween[panel]:Cancel()
		panelTween[panel] = nil
	end
	if GuiService.ReducedMotionEnabled then
		panel.GroupTransparency = 0
		panel.Position = home
		panel.Visible = visible
		return
	end
	if visible then
		playSound("Click", 0.35)
	end
	if visible and not panel.Visible then
		panel.GroupTransparency = 1
		panel.Position = home + UDim2.fromOffset(0, PANEL_RISE)
	end
	panel.Visible = true
	local tween = TweenService:Create(panel, PANEL_FADE, {
		GroupTransparency = if visible then 0 else 1,
		Position = if visible then home else home + UDim2.fromOffset(0, PANEL_RISE),
	})
	panelTween[panel] = tween
	if not visible then
		tween.Completed:Connect(function(playbackState)
			if playbackState == Enum.PlaybackState.Completed and not shown[panel] then
				panel.Visible = false
			end
		end)
	end
	tween:Play()
end

local resultPanel = new("CanvasGroup", {
	Name = "Result",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.42),
	Size = UDim2.fromOffset(470, 270),
	BackgroundColor3 = Color3.fromRGB(20, 25, 35),
	BackgroundTransparency = 0.1,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 8,
}, gui)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, resultPanel)
stylePanel(resultPanel)
local resultText = new("TextLabel", {
	Name = "Text",
	Position = UDim2.fromOffset(18, 14),
	Size = UDim2.new(1, -36, 1, -24),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextColor3 = Color3.new(1, 1, 1),
	TextWrapped = true,
	RichText = true,
	TextYAlignment = Enum.TextYAlignment.Top,
	ZIndex = 9,
}, resultPanel)

-- The request board: cards from dispatch, shown while the plane is parked with no
-- request in hand. It sits beside the minimap, so the storm can be read while choosing.
local boardPanel = new("CanvasGroup", {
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
stylePanel(boardPanel)
new("TextLabel", {
	Name = "Title",
	Position = UDim2.fromOffset(14, 6),
	Size = UDim2.new(1, -28, 0, 26),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextColor3 = Color3.new(1, 1, 1),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Requests from dispatch",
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
treatAction:WaitForChild("TouchBinding").UIButton = treatButton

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

---------------------------------------------------------------------------
-- Logbook: kept by the server, shown from the request board
---------------------------------------------------------------------------

local logbook = Logbook.new()
local logbookSaved = false
local logbookLoaded = false -- true once the server has sent the pilot's logbook
local remotes = nil
local freshNews = {} -- When stamps of flights with news the pilot has not yet read
local freshCount = 0
local logbookButton
local applyPlane -- set further down: puts the pilot in the plane the logbook says they fly

local function addNews(fresh)
	if type(fresh) ~= "table" then
		return
	end
	for _, when in fresh do
		if not freshNews[when] then
			freshNews[when] = true
			freshCount += 1
		end
	end
	if logbookButton then
		logbookButton.Text = if freshCount > 0 then "Logbook: news!" else "Logbook"
		logbookButton.BackgroundColor3 = if freshCount > 0 then Color3.fromRGB(200, 150, 40) else Color3.fromRGB(70, 90, 140)
	end
end

-- Takes the server's copy of the logbook as the truth.
local function adoptLogbook(book, saved, fresh)
	logbook = Logbook.clean(Config, book)
	logbookSaved = saved == true
	logbookLoaded = true
	coins = logbook.Coins
	addNews(fresh)
	if applyPlane then
		applyPlane()
	end
end

task.spawn(function()
	remotes = shared:WaitForChild("Remotes", 10)
	if remotes then
		local ok, book, saved, fresh = pcall(function()
			return remotes:WaitForChild("GetLogbook"):InvokeServer()
		end)
		if ok and book then
			adoptLogbook(book, saved, fresh)
		end
	end
end)

-- Writes a finished flight in the logbook: here at once, so it shows straight away,
-- and on the server, which keeps the copy that counts.
local function logFlight(entry)
	Logbook.record(Config, logbook, entry, os.time())
	coins = logbook.Coins
	if remotes then
		task.spawn(function()
			local ok, book, saved, fresh = pcall(function()
				return remotes.RecordFlight:InvokeServer(entry)
			end)
			if ok and book then
				adoptLogbook(book, saved, fresh)
			end
		end)
	else
		addNews(Logbook.hear(Config, logbook, false))
	end
end

logbookButton = new("TextButton", {
	Name = "LogbookButton",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 3),
	Size = UDim2.fromOffset(112, 32),
	BackgroundColor3 = Color3.fromRGB(70, 90, 140),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Logbook",
	ZIndex = 9,
}, boardPanel)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, logbookButton)
styleButton(logbookButton)

local logbookPanel = new("CanvasGroup", {
	Name = "Logbook",
	Position = boardPanel.Position,
	Size = boardPanel.Size,
	BackgroundColor3 = Color3.fromRGB(20, 25, 35),
	BorderSizePixel = 0,
	Active = true,
	Visible = false,
	ZIndex = 20,
}, gui)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, logbookPanel)
stylePanel(logbookPanel)
new("TextLabel", {
	Name = "Title",
	Position = UDim2.fromOffset(14, 6),
	Size = UDim2.new(1, -140, 0, 26),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 17,
	TextColor3 = Color3.new(1, 1, 1),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Logbook",
	ZIndex = 21,
}, logbookPanel)
local logbookClose = new("TextButton", {
	Name = "Close",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 3),
	Size = UDim2.fromOffset(124, 32),
	BackgroundColor3 = Color3.fromRGB(50, 140, 80),
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Back",
	ZIndex = 21,
}, logbookPanel)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, logbookClose)
styleButton(logbookClose)
local logbookTotals = new("TextLabel", {
	Name = "Totals",
	Position = UDim2.fromOffset(14, 36),
	Size = UDim2.new(1, -28, 0, 36),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = Color3.fromRGB(200, 208, 222),
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	ZIndex = 21,
}, logbookPanel)
local logbookList = new("ScrollingFrame", {
	Name = "Entries",
	Position = UDim2.fromOffset(10, 76),
	Size = UDim2.new(1, -20, 1, -84),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
	ZIndex = 21,
}, logbookPanel)
new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, logbookList)

local function showLogbook(visible)
	showPanel(logbookPanel, visible)
	if not visible then
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = logbookButton
		end
		return
	end
	logbookTotals.Text = string.format(
		"%d flight%s, %d animal%s flown, %d arrived relaxed. %s",
		logbook.Flights,
		if logbook.Flights == 1 then "" else "s",
		logbook.Animals,
		if logbook.Animals == 1 then "" else "s",
		logbook.Relaxed,
		if logbookSaved then "Saved between sessions." else "Not saved here: this logbook lasts until you leave."
	)
	for _, child in logbookList:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if #logbook.Entries == 0 then
		new("TextLabel", {
			Size = UDim2.new(1, -8, 0, 40),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			TextSize = 14,
			TextColor3 = Color3.new(1, 1, 1),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "No flights yet. Every animal you fly will be written here.",
			ZIndex = 22,
		}, logbookList)
	end
	for index, entry in logbook.Entries do
		local words = Logbook.describe(Config, entry)
		local row = new("Frame", {
			Name = "Entry" .. index,
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Color3.fromRGB(38, 46, 62),
			BorderSizePixel = 0,
			LayoutOrder = index,
			ZIndex = 21,
		}, logbookList)
		new("UICorner", { CornerRadius = UDim.new(0, 8) }, row)
		styleCard(row, words.color)
		new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, row)
		new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		local head = new("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, LayoutOrder = 1, ZIndex = 22 }, row)
		local tag = new("TextLabel", {
			Size = UDim2.fromOffset(130, 20),
			BackgroundColor3 = words.color,
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = Color3.new(1, 1, 1),
			Text = words.label,
			ZIndex = 22,
		}, head)
		new("UICorner", { CornerRadius = UDim.new(0, 6) }, tag)
		new("TextLabel", {
			Position = UDim2.fromOffset(138, 0),
			Size = UDim2.new(1, -138, 1, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = string.format("%s  (%s)", words.route, words.detail),
			ZIndex = 22,
		}, head)
		new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			TextColor3 = Color3.fromRGB(255, 235, 190),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = table.concat(words.animals, "\n"),
			LayoutOrder = 2,
			ZIndex = 22,
		}, row)
		if #words.news > 0 then
			-- News not read before is marked, and brighter.
			local isNew = freshNews[entry.When] == true
			new("TextLabel", {
				Name = "News",
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Font = if isNew then Enum.Font.GothamBold else Enum.Font.GothamMedium,
				TextSize = 13,
				TextColor3 = if isNew then Color3.fromRGB(255, 220, 80) else Color3.fromRGB(150, 220, 170),
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = (if isNew then "NEW  " else "Since then: ") .. table.concat(words.news, " "),
				LayoutOrder = 3,
				ZIndex = 22,
			}, row)
		end
	end
	-- Opening the logbook reads the news.
	freshNews = {}
	freshCount = 0
	addNews({})
	logbookList.CanvasPosition = Vector2.zero
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = logbookClose
	end
end
logbookButton.Activated:Connect(function()
	showLogbook(true)
end)
logbookClose.Activated:Connect(function()
	showLogbook(false)
end)
-- Test hook: DebugLogbook opens (true) or closes (false) the logbook.
player:GetAttributeChangedSignal("DebugLogbook"):Connect(function()
	showLogbook(player:GetAttribute("DebugLogbook") == true)
end)

---------------------------------------------------------------------------
-- Hangar: the planes, bought with coins and chosen from the request board
---------------------------------------------------------------------------

local hangarButton = new("TextButton", {
	Name = "HangarButton",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -130, 0, 3),
	Size = UDim2.fromOffset(84, 32),
	BackgroundColor3 = Color3.fromRGB(70, 90, 140),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	Text = "Hangar",
	ZIndex = 9,
}, boardPanel)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, hangarButton)
styleButton(hangarButton)

-- The hangar is a room (studio/build_hangar.luau). The camera goes inside, the planes
-- are shown there one at a time, turning slowly, and this panel says what each one is.
local hangarPanel = new("CanvasGroup", {
	Name = "Hangar",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -14),
	Size = UDim2.fromOffset(640, 150),
	BackgroundColor3 = Color3.fromRGB(20, 25, 35),
	BorderSizePixel = 0,
	Active = true,
	Visible = false,
	ZIndex = 20,
}, views.gui)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, hangarPanel)
stylePanel(hangarPanel)

local showHangar
local hangarAction
do
	local function words(name, position, size, textSize, color, font)
		return new("TextLabel", {
			Name = name,
			Position = position,
			Size = size,
			BackgroundTransparency = 1,
			Font = font or Enum.Font.GothamBold,
			TextSize = textSize,
			TextColor3 = color,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			ZIndex = 21,
		}, hangarPanel)
	end
	local function press(name, text, position, size, color)
		local b = new("TextButton", {
			Name = name,
			Text = text,
			Position = position,
			Size = size,
			BackgroundColor3 = color,
			Font = Enum.Font.GothamBold,
			TextSize = 15,
			TextColor3 = Color3.new(1, 1, 1),
			TextWrapped = true,
			ZIndex = 21,
		}, hangarPanel)
		new("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
		styleButton(b)
		return b
	end
	local title = words("Title", UDim2.fromOffset(66, 10), UDim2.fromOffset(330, 26), 21, Color3.new(1, 1, 1))
	local about = words("About", UDim2.fromOffset(66, 40), UDim2.fromOffset(330, 70), 13, Color3.fromRGB(200, 208, 222), Enum.Font.GothamMedium)
	local purse = words("Coins", UDim2.fromOffset(66, 116), UDim2.fromOffset(330, 22), 14, THEME.Gold)
	local previous = press("Previous", "<", UDim2.fromOffset(10, 30), UDim2.fromOffset(44, 90), Color3.fromRGB(70, 90, 140))
	local following = press("Next", ">", UDim2.fromOffset(404, 30), UDim2.fromOffset(44, 90), Color3.fromRGB(70, 90, 140))
	local action = press("Action", "", UDim2.fromOffset(462, 14), UDim2.fromOffset(166, 62), Color3.fromRGB(50, 140, 80))
	local close = press("Close", "Back to requests", UDim2.fromOffset(462, 88), UDim2.fromOffset(166, 46), Color3.fromRGB(60, 70, 85))
	previous.TextSize, following.TextSize = 24, 24
	local index, shownKey, actionKey = 1, nil, nil
	local busy = false

	local function clearDisplay()
		for _, entry in views.display or {} do
			entry.part:Destroy()
		end
		views.display = nil
		shownKey = nil
	end

	local function draw()
		local entry = Config.Planes[index]
		if shownKey ~= entry.Key then
			clearDisplay()
			shownKey = entry.Key
			views.display = PlaneModels.build(entry.Key, world, ReplicatedStorage.RescueFlight:FindFirstChild("PlaneMeshes"))
		end
		local owned = table.find(logbook.Planes, entry.Key) ~= nil
		local flying = logbook.Plane == entry.Key
		local short = entry.Price - coins
		title.Text = string.format("%s  (%d of %d)", entry.Name, index, #Config.Planes)
		about.Text = string.format(
			"%s\n%d crate spaces, %d lb of animals and crates on full tanks.\nCruise %d, boost %d.",
			entry.About,
			entry.Spaces,
			entry.Payload - entry.PilotWeight,
			entry.CruiseSpeed,
			entry.BoostSpeed
		)
		purse.Text = string.format("You have %d coins", coins)
		action.Text = if flying
			then "Flying this"
			elseif owned then "Fly this"
			elseif short <= 0 then string.format("Buy: %d coins", entry.Price)
			else string.format("%d coins\n(%d more)", entry.Price, short)
		action.BackgroundColor3 = if flying
			then Color3.fromRGB(60, 70, 85)
			elseif owned or short <= 0 then Color3.fromRGB(50, 140, 80)
			else Color3.fromRGB(90, 80, 60)
		action.AutoButtonColor = not flying
		actionKey = if not flying and (owned or short <= 0) then entry.Key else nil
		previous.Visible = #Config.Planes > 1
		following.Visible = #Config.Planes > 1
	end

	-- Buys the plane, or switches to it if it is already owned. The server decides.
	hangarAction = function(key)
		if busy or not mission or mission.phase ~= "board" then
			return
		end
		busy = true
		local owned = table.find(logbook.Planes, key) ~= nil
		if remotes then
			local ok, book, saved = pcall(function()
				return remotes[if owned then "ChoosePlane" else "BuyPlane"]:InvokeServer(key)
			end)
			if ok and book then
				adoptLogbook(book, saved)
			end
		else
			if owned then
				Logbook.choose(Config, logbook, key)
			else
				Logbook.buy(Config, logbook, key)
			end
			coins = logbook.Coins
			if applyPlane then
				applyPlane()
			end
		end
		busy = false
		if shown[hangarPanel] then
			draw()
		end
	end

	showHangar = function(visible)
		local was = shown[hangarPanel] == true
		showPanel(hangarPanel, visible)
		views.hangar = visible
		if views.refresh then
			views.refresh()
		end
		if not visible then
			clearDisplay()
			if was and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
				GuiService.SelectedObject = hangarButton
			end
			return
		end
		if not was then
			-- Open on the plane being flown.
			for at, entry in Config.Planes do
				if entry.Key == logbook.Plane then
					index = at
				end
			end
		end
		draw()
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = close
		end
	end

	local function step(by)
		index = (index - 1 + by) % #Config.Planes + 1
		playSound("Click", 0.35)
		draw()
	end
	previous.Activated:Connect(function()
		step(-1)
	end)
	following.Activated:Connect(function()
		step(1)
	end)
	action.Activated:Connect(function()
		if actionKey then
			hangarAction(actionKey)
		end
	end)
	close.Activated:Connect(function()
		showHangar(false)
	end)
	-- Test hook: DebugHangarStep moves to the next (1) or previous (-1) plane.
	player:GetAttributeChangedSignal("DebugHangarStep"):Connect(function()
		local by = player:GetAttribute("DebugHangarStep")
		if typeof(by) == "number" and shown[hangarPanel] then
			step(by)
		end
	end)
end
hangarButton.Activated:Connect(function()
	showHangar(true)
end)
-- Test hooks: DebugHangar opens (true) or closes (false) the hangar; DebugPlane asks
-- for a plane by key, buying it if it is not owned.
player:GetAttributeChangedSignal("DebugHangar"):Connect(function()
	showHangar(player:GetAttribute("DebugHangar") == true)
end)
player:GetAttributeChangedSignal("DebugPlane"):Connect(function()
	if player:GetAttribute("DebugPlane") then
		hangarAction(player:GetAttribute("DebugPlane"))
	end
end)

-- Puts the request's animals beside a runway, or clears them when aboard. An animal
-- whose kind has a model in ReplicatedStorage.RescueFlight.AnimalModels is shown as
-- itself; the rest wait in crates. They hop to and from the plane rather than popping.
local animalModels = ReplicatedStorage.RescueFlight:FindFirstChild("AnimalModels")
local animalEntries = {}
local animalMoves = {}
local animalStrip = nil -- the Name of the strip the animals are shown at
local staff = {} -- the shelter worker at each strip, by the strip's Name
local loadingUntil = 0
local TINY = 0.15 -- size of an animal as it goes into, or comes out of, the plane

-- On a small screen the animals are drawn larger still, or they are specks.
local function animalScale()
	local small = math.clamp((1 - hudScale.Scale) / 0.25, 0, 1)
	return Config.AnimalModelScale * (1 + (Config.AnimalSmallScreenScale - 1) * small)
end

-- The turn about the vertical that takes one level direction to another: positive is
-- to the left.
local function signedTurn(from, to)
	return math.atan2(from:Cross(to).Y, from:Dot(to))
end

-- `position` is the centre of the crate-sized space the animal stands in. A model can
-- also be tipped nose-up (pitch), tipped to its side (roll), and made taller and
-- thinner or shorter and fatter (stretch: 1 is its own shape).
local function poseAnimal(entry, position, facing, scale, pitch, roll, stretch)
	if entry.isModel then
		-- Oversized from the air; down to its proper size against people once the plane is beside it.
		entry.fit = entry.fit or math.min(1, (Config.AnimalHeights[entry.animal.Kind] or 4) / (entry.unitSize.Y * Config.AnimalModelScale))
		local size = animalScale() * scale * (1 + (entry.fit - 1) * views.near)
		if entry.sized ~= size then
			entry.sized = size
			entry.instance:ScaleTo(size)
		end
		stretch = stretch or 1
		local body = entry.body
		local full = entry.unitSize * size
		local wide = 1 / math.sqrt(stretch)
		body.Size = full * Vector3.new(wide, stretch, wide)
		-- The body grows from its middle, so it is lifted to keep its feet on the ground.
		local feet = position - Vector3.new(0, 3, 0) + Vector3.new(0, (stretch - 1) * full.Y / 2, 0)
		entry.instance:PivotTo(CFrame.lookAt(feet, feet + facing) * CFrame.Angles(pitch or 0, 0, roll or 0))
	else
		entry.instance.Size = Vector3.one * 6 * scale
		entry.instance.CFrame = CFrame.lookAt(position, position + facing)
	end
end

-- One word for how an animal is doing right now.
local function moodWord(animal)
	local mood = mission.request and mission.request.Moods[animal.Name]
	local calm = mission.calm[animal.Name] or 1
	if calm >= 1 then
		return if mood == "scared" then "relaxed" else "playful"
	elseif calm < 0.5 then
		return "scared"
	end
	return if mood == "scared" then "settling" else "shaken"
end

local function labelAnimal(entry)
	-- Staggered heights keep the names apart when the animals are seen end on.
	entry.label = worldLabel(entry.spot + Vector3.new(0, 3 * animalScale() + entry.index * 4, 0), 700, Color3.fromRGB(255, 235, 190))
	entry.label.label.TextSize = 14
	entry.label.label.Text = string.format("%s the %s: %s", entry.animal.Name, entry.animal.Kind, moodWord(entry.animal))
end

local function clearAnimals()
	for _, entry in animalEntries do
		if entry.label then
			removeWorldLabel(entry.label)
		end
	end
	table.clear(animalEntries)
	table.clear(animalMoves)
	animalStrip = nil
	crateFolder:ClearAllChildren()
end

-- A row in front of the airfield's animal shelter: where animals wait to be collected,
-- and where they gather once delivered. They stand facing the runway.
local function shelterSpot(strip, index, count)
	local row = Config.ShelterRow
	local back = row.Back + (index - (count + 1) / 2) * row.Spacing
	return strip.Center + FlightModel.right(strip.Yaw) * row.Right - FlightModel.forward(strip.Yaw) * back + Vector3.new(0, 5.6, 0)
end

-- The shelter worker stands at the near end of that row, close enough to reach the
-- first animal.
local function staffHome(strip, count)
	local bigger = animalScale() / Config.AnimalModelScale -- animals are drawn larger on a small screen
	return shelterSpot(strip, 1 - 0.8 * bigger, count) - Vector3.new(0, 3, 0)
end
for _, strip in Config.Strips do
	local home = staffHome(strip, 0)
	local worker = {
		figure = ShelterStaff.build(world, strip.Name, Config.StaffScale * animalScale() / Config.AnimalModelScale),
		strip = strip,
		pos = home,
		target = home,
		facing = -FlightModel.right(strip.Yaw),
		pose = {},
	}
	staff[strip.Name] = worker
	ShelterStaff.pose(worker.figure, CFrame.lookAt(home, home + worker.facing), worker.pose)
end

-- Whoever the animals are being flown to waits at the drop-off, past the far end of the
-- row from the shelter worker: the adopting family, the vet, a foster carer. They are
-- moved like the workers, so they wave the plane in and cheer the animals over.
views.ungreet = function()
	for key, person in staff do
		if person.waiting then
			if person.label then
				removeWorldLabel(person.label)
			end
			person.figure.model:Destroy()
			staff[key] = nil
		end
	end
end
views.greet = function(request)
	views.ungreet()
	local strip = stripsByName[request.Dropoff]
	local bigger = animalScale() / Config.AnimalModelScale
	local count = #request.Animals
	for index, who in ShelterStaff.Waiting[request.Reason.Key] or {} do
		local scale = Config.StaffScale * bigger * who.Scale
		local home = shelterSpot(strip, count + who.Along * bigger, count) - FlightModel.right(strip.Yaw) * (who.Out or 0) * bigger - Vector3.new(0, 3, 0)
		local person = {
			figure = ShelterStaff.build(world, who.Look, scale),
			strip = strip,
			pos = home,
			target = home,
			facing = -FlightModel.right(strip.Yaw),
			pose = {},
			waiting = true,
		}
		if who.Label then
			person.label = worldLabel(home + Vector3.new(0, 5.4 * scale + 4, 0), 500, Color3.fromRGB(190, 235, 255))
			person.label.label.TextSize = 14
			person.label.label.Text = string.format(who.Label, Requests.names(request.Animals))
		end
		staff["Waiting" .. index] = person
		ShelterStaff.pose(person.figure, CFrame.lookAt(home, home + person.facing), person.pose)
	end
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
	entry.moving = true
	poseAnimal(entry, from, entry.facing, scaleFrom)
end

-- How an animal carries itself standing still. Each is one solid shape, so the life is
-- in how the whole body moves: a happy dog wags and hops, a cat sways and stretches, a
-- rabbit twitches and sits up, and a frightened animal crouches and shivers. Unless it
-- is frightened it turns to watch the shelter worker or the plane.
local function standAnimal(entry, now, dt)
	local kind = entry.animal.Kind
	local calm = mission.calm[entry.animal.Name] or 1
	local t = now + entry.index * 1.7
	local cat = kind:find("cat") ~= nil or kind == "kitten"
	local rabbit = kind == "rabbit"
	local scared = calm < 0.5

	local wanted = 0
	if not scared then
		local worker = animalStrip and staff[animalStrip]
		local nearWorker = worker and (worker.pos - entry.spot).Magnitude < 45
		local nearPlane = (state.pos - entry.spot).Magnitude < 260
		local point = nil
		if nearWorker and (not nearPlane or t % 8 < 4) then
			point = worker.pos
		elseif nearPlane then
			point = state.pos
		end
		local toward = point and (point - entry.spot) * Vector3.new(1, 0, 1)
		if toward and toward.Magnitude > 1 then
			wanted = math.clamp(signedTurn(entry.facing, toward.Unit), -0.9, 0.9)
		end
	end
	entry.turn = (entry.turn or 0) + (wanted - (entry.turn or 0)) * math.min(1, 3 * dt)

	local yaw, pitch, roll, lift, slide = entry.turn, 0, 0, 0, 0
	local stretch = 1 + 0.02 * math.sin(t * 2.2) -- breathing
	if scared then
		stretch = 0.9
		pitch = -0.08
		yaw += math.sin(t * 38) * 0.03
		slide = math.sin(t * 38) * 0.15
	elseif calm >= 1 and entry.mood ~= "scared" then
		if rabbit then
			local twitch = t % 3.2
			if twitch < 0.9 then
				local hop = math.abs(math.sin(twitch / 0.9 * math.pi * 3))
				lift = hop * 0.5
				stretch = 0.94 + 0.1 * hop
			end
			local sitUp = (t + 1.3) % 7
			if sitUp < 1.4 then
				stretch += 0.1 * math.sin(sitUp / 1.4 * math.pi)
			end
		elseif cat then
			roll = 0.07 * math.sin(t * 1.3)
			local bow = t % 6.5
			if bow < 1.6 then
				local down = math.sin(bow / 1.6 * math.pi)
				stretch -= 0.1 * down
				pitch = -0.14 * down
			end
		else
			yaw += 0.1 * math.sin(t * 15) -- the whole dog wags
			roll = 0.16 * math.clamp(math.sin(t * 0.8) * 2.5, -1, 1) -- head on one side, then the other
			local bounce = t % 4.2
			if bounce < 1.1 then
				local hop = math.abs(math.sin(bounce / 1.1 * math.pi * 2))
				lift = hop * 1.6
				stretch = 0.9 + 0.2 * hop
				pitch = 0.12 * math.cos(bounce / 1.1 * math.pi * 2)
			end
		end
	else
		roll = 0.08 * math.sin(t * 0.7)
		if calm >= 1 and not cat and not rabbit then
			yaw += 0.05 * math.sin(t * 9)
		end
	end
	-- Reaching the shelter, one that is not frightened jumps and spins once.
	if entry.spinStart then
		local a = (now - entry.spinStart) / 0.8
		if a >= 1 or scared then
			entry.spinStart = nil
		else
			yaw += 2 * math.pi * (1 - (1 - a) ^ 3)
			lift += math.sin(math.pi * a) * 2.5
		end
	end
	local side = entry.facing:Cross(Vector3.yAxis)
	local facing = CFrame.Angles(0, yaw, 0) * entry.facing
	poseAnimal(entry, entry.spot + Vector3.new(0, lift, 0) + side * slide, facing, 1, pitch, roll, stretch)
end

local function updateAnimals(dt)
	local now = os.clock()
	local beside = animalStrip ~= nil
		and state.pos.Y < 45
		and FlightModel.flatDistance(state.pos, stripsByName[animalStrip].Center) < Config.AnimalNearRange
	views.near = math.clamp(views.near + (if beside then dt else -dt) / 1.2, 0, 1)
	for index = #animalMoves, 1, -1 do
		local move = animalMoves[index]
		local a = math.clamp((now - move.start) / move.duration, 0, 1)
		if a >= 1 then
			table.remove(animalMoves, index)
			move.entry.moving = false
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
			-- Each hop: squashed on the ground, stretched in the air, nose up on the way
			-- up and down on the way down.
			local phase = (move.hops * a) % 1
			local up = math.sin(math.pi * phase)
			local at = move.from:Lerp(move.to, a) + Vector3.new(0, up * 4 * scale, 0)
			poseAnimal(move.entry, at, move.facing, scale, 0.22 * math.cos(math.pi * phase), 0, 0.86 + 0.26 * up)
		end
	end
	for _, entry in animalEntries do
		if entry.isModel and not entry.moving then
			standAnimal(entry, now, dt)
		end
	end
end

-- Moves the shelter workers. Each walks to the end of the row of animals, waves at a
-- plane coming in and at animals leaving, cheers the ones arriving, and bends down to
-- pet the nearest one while they wait.
local POSE_KEYS = { "Lean", "Rise", "ArmL", "ArmR", "ArmLOut", "ArmROut", "LegL", "LegR", "HeadTurn", "HeadTilt" }
local function updateStaff(dt)
	local now = os.clock()
	for name, worker in staff do
		if (state.pos - worker.pos).Magnitude > 1500 then
			continue -- too far away to see
		end
		local t = now + worker.strip.Yaw * 7
		local want = {}
		local look = nil
		local travel = worker.target - worker.pos
		if travel.Magnitude > 0.2 then
			worker.pos += travel.Unit * math.min(travel.Magnitude, 10 * dt)
			look = worker.pos + travel
			local swing = math.sin(now * 9) * 0.7
			want.LegL, want.LegR, want.ArmL, want.ArmR = swing, -swing, -swing * 0.7, swing * 0.7
			want.Rise = math.abs(math.cos(now * 9)) * 0.08
		else
			local moving, toShelter, centre = 0, false, Vector3.zero
			local nearest, nearestDistance = nil, math.huge
			if animalStrip == worker.strip.Name then
				for _, entry in animalEntries do
					if entry.moving or entry.goal then
						moving += 1
						centre += entry.instance:GetPivot().Position
						toShelter = toShelter or entry.goal ~= nil or entry.toShelter == true
					else
						local distance = (entry.spot - worker.pos).Magnitude
						if distance < nearestDistance then
							nearest, nearestDistance = entry, distance
						end
					end
				end
			end
			local planeDistance = FlightModel.flatDistance(state.pos, worker.pos)
			local wave = false
			if moving > 0 then
				look = centre / moving
				if toShelter then
					-- Arms up, bouncing on the spot, as they come over.
					local beat = math.abs(math.sin(now * 7))
					want.ArmL, want.ArmR = 2.7, 2.7
					want.ArmLOut, want.ArmROut = 0.3 + 0.25 * beat, 0.3 + 0.25 * beat
					want.Rise = beat * 0.5
				else
					wave = true
				end
			elseif nearest and nearestDistance < 10 * animalScale() / Config.AnimalModelScale and t % 9 < 5.5 then
				look = nearest.spot
				want.Lean = 0.75
				want.ArmR = 0.75 + 0.3 * math.sin(now * 6)
				want.HeadTilt = 0.12
			elseif planeDistance < 650 and state.mode ~= "parked" then
				look = state.pos
				wave = true
			else
				if planeDistance < 300 then
					look = state.pos
				end
				want.HeadTurn = 0.4 * math.sin(t * 0.5)
				want.ArmLOut = 0.06 + 0.02 * math.sin(t * 2)
				want.ArmROut = want.ArmLOut
			end
			if wave then
				want.ArmR = 2.75
				want.ArmROut = 0.35 + 0.35 * math.sin(now * 8)
				want.HeadTilt = 0.08
			end
		end
		-- Poses run into one another rather than snapping.
		local blend = math.min(1, 12 * dt)
		for _, key in POSE_KEYS do
			local current = worker.pose[key] or 0
			worker.pose[key] = current + ((want[key] or 0) - current) * blend
		end
		local wanted = -FlightModel.right(worker.strip.Yaw)
		if look then
			local toward = (look - worker.pos) * Vector3.new(1, 0, 1)
			if toward.Magnitude > 0.5 then
				wanted = toward.Unit
			end
		end
		worker.facing = CFrame.Angles(0, signedTurn(worker.facing, wanted) * math.min(1, 6 * dt), 0) * worker.facing
		ShelterStaff.pose(worker.figure, CFrame.lookAt(worker.pos, worker.pos + worker.facing), worker.pose)
	end
end

-- An animal that has just hopped out beside the plane: it gets its name label and
-- speaks, and if it has somewhere to go on to (entry.goal, the shelter), it sets off
-- after a moment.
local function steppedOut(entry)
	labelAnimal(entry)
	local kind = entry.animal.Kind
	local voice = if kind:find("cat") or kind == "kitten" then "Meow" elseif kind == "rabbit" then nil else "Bark"
	if voice then
		playSound(voice, 0.5, 0.9 + (entry.index % 3) * 0.1)
	end
	task.delay(1.3, function()
		if not entry.goal or not table.find(animalEntries, entry) then
			return
		end
		if entry.label then
			removeWorldLabel(entry.label)
			entry.label = nil
		end
		local from = entry.spot
		local distance = (entry.goal - from).Magnitude
		entry.spot = entry.goal
		entry.facing = entry.goalFacing
		entry.goal = nil
		entry.toShelter = true
		hopAnimal(entry, from, entry.spot, 0, math.clamp(distance / 32, 0.8, 3.2), math.max(2, math.round(distance / 10)), 1, 1, function(arrived)
			arrived.toShelter = false
			arrived.spinStart = os.clock()
			labelAnimal(arrived)
		end)
	end)
end

-- Puts `animals` beside a runway in place of any shown before. With besidePlane they
-- gather next to the parked plane, where the camera can see them; otherwise they wait
-- in front of the airfield's shelter. `from` is "plane" to hop out of the plane, "previous" to
-- hop over from where they stood before, or nil to just appear. With "plane", `arriving`
-- (optional) names the ones that hop out; the rest are already standing there.
local function placeCrates(stripName, besidePlane, from, animals, arriving)
	local previous = {}
	for _, entry in animalEntries do
		previous[entry.animal.Name] = entry.spot
	end
	clearAnimals()
	local strip = stripName and stripsByName[stripName]
	if not strip or not animals then
		return
	end
	animalStrip = stripName
	if not besidePlane then
		staff[stripName].target = staffHome(strip, #animals)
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
	for index, animal in animals do
		local spot
		if besidePlane then
			-- Fanned out, the nearest one widest, so none hides behind another from the cockpit.
			local fan = (#animals - index) * 5.5 * animalScale()
			spot = planeSpot + side * (strip.Width / 2 + 6 + fan) + fwd * (14 + index * 16)
		else
			spot = shelterSpot(strip, index, #animals)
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
		local entry = {
			instance = instance,
			isModel = template ~= nil,
			animal = animal,
			index = index,
			spot = spot,
			facing = if besidePlane then -side else -FlightModel.right(strip.Yaw),
			mood = mission.request.Moods[animal.Name],
			body = template and instance.PrimaryPart,
			unitSize = template and instance.PrimaryPart.Size / instance:GetScale(),
		}
		table.insert(animalEntries, entry)
		-- A frightened animal moves slowly and hangs back; the rest keep a steady pace.
		local nervous = (mission.calm[animal.Name] or 1) < 0.5
		if from == "plane" and (not arriving or table.find(arriving, animal)) then
			hopAnimal(entry, planeSpot, spot, (index - 1) * 0.3, if nervous then 1.4 else 0.9, if nervous then 2 else 3, TINY, 1, steppedOut)
		elseif from == "previous" and previous[animal.Name] then
			local distance = (spot - previous[animal.Name]).Magnitude
			local duration = math.clamp(distance / (if nervous then 18 else 30), 0.6, 4)
			local delay = (index - 1) * 0.15 + (if nervous then 0.6 else 0)
			hopAnimal(entry, previous[animal.Name], spot, delay, duration, math.max(2, math.round(distance / 10)), 1, 1, labelAnimal)
		else
			poseAnimal(entry, spot, entry.facing, 1)
			labelAnimal(entry)
		end
	end
end

-- Sends the animals in `load` hopping into the parked plane. Any others stay where they are.
local function boardAnimals(load)
	local staying, count, longest = {}, 0, 0
	for _, entry in animalEntries do
		if table.find(load, entry.animal) then
			if entry.label then
				removeWorldLabel(entry.label)
				entry.label = nil
			end
			local nervous = (mission.calm[entry.animal.Name] or 1) < 0.5
			local duration = if nervous then 1.4 else 0.9
			local planeSpot = Vector3.new(state.pos.X, entry.spot.Y, state.pos.Z)
			hopAnimal(entry, entry.spot, planeSpot, count * 0.3, duration, if nervous then 2 else 3, 1, TINY, function(done)
				done.instance:Destroy()
			end)
			longest = math.max(longest, count * 0.3 + duration)
			count += 1
		else
			table.insert(staying, entry)
		end
	end
	loadingUntil = os.clock() + longest
	animalEntries = staying
end

-- The plane starts parked at the first strip. Until a request is accepted there is no
-- mission, only the board.
weather = FlightModel.calmWeather()
state = FlightModel.new(Config, weather)
local requests = {}

local function idleMission()
	return {
		phase = "board",
		animals = {}, -- every animal on the request
		waiting = {}, -- still at the pickup
		delivered = {}, -- handed over at the drop-off
		aboard = {}, -- in the plane now
		arrivals = {}, -- a line for each animal handed over, for the result panel
		calm = {}, -- by name, 0 (shaking) to 1 (relaxed)
		said = {}, -- by name, how settled each was when a line about it was last shown
		sick = {}, -- by name, true once that animal has been sick
		sickCount = 0,
		treats = Config.Temperament.Treats,
		handling = 0, -- how hard the plane is being flown, averaged over a moment
		warnedAt = 0,
		relaxed = 0,
		cargo = 0,
		elapsed = 0,
		rough = 0,
		started = false,
		done = false,
	}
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

-- Windsocks built by studio/build_airports.luau: each streams from the top of its
-- pole, downwind, and droops when the wind is light.
local windsocks = {}
for _, strip in Config.Strips do
	local airfield = greyBox:WaitForChild(strip.Name):FindFirstChild("Airfield")
	local sock = airfield and airfield:FindFirstChild("Windsock")
	if sock and sock:GetAttribute("Pivot") then
		table.insert(windsocks, sock)
	end
end
local function setWindsocks()
	local wind = weather.wind
	local strength = math.clamp(wind.Magnitude / 20, 0, 1)
	local along = if wind.Magnitude > 0.5 then wind.Unit else Vector3.xAxis
	local droop = math.rad(75 * (1 - strength))
	for _, sock in windsocks do
		local pivot = sock:GetAttribute("Pivot")
		-- A cylinder's axis is its x: point that downwind, tipped down by the droop.
		local level = CFrame.lookAt(pivot, pivot + along) * CFrame.Angles(0, math.rad(90), 0)
		sock.CFrame = level * CFrame.Angles(0, 0, -droop) * CFrame.new(sock.Size.X / 2, 0, 0)
	end
end

local function drawStorm()
	setWindsocks()
	stormFolder:ClearAllChildren()
	for _, disc in stormDiscs do
		disc:Destroy()
	end
	table.clear(stormDiscs)
	for index, cell in weather.cells do
		-- The rain: a faint column that shows exactly where the storm is.
		new("Part", {
			Name = "Cell",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(330, cell.Radius * 2, cell.Radius * 2),
			CFrame = CFrame.new(cell.Center + Vector3.new(0, 165, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color = Color3.fromRGB(70, 76, 92),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.72,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		}, stormFolder)
		-- The cloud: dark billows heaped above the rain, over the highest flying height.
		local puffs = Random.new(index * 97 + math.floor(cell.Center.X))
		for puff = 1, 9 do
			local angle = puff / 9 * math.pi * 2 + puffs:NextNumber(-0.3, 0.3)
			local out = if puff == 1 then 0 else cell.Radius * puffs:NextNumber(0.35, 0.8)
			local size = cell.Radius * puffs:NextNumber(0.55, 0.85)
			local shade = puffs:NextInteger(105, 145)
			new("Part", {
				Name = "Puff",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(size, size, size) * 1.6,
				Position = cell.Center + Vector3.new(math.cos(angle) * out, 330 + size * 0.55 + puffs:NextNumber(0, 60), math.sin(angle) * out),
				Color = Color3.fromRGB(shade, shade + 2, shade + 8),
				Material = Enum.Material.SmoothPlastic,
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
			}, stormFolder)
		end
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

-- Coins are counted up where the pilot can watch: the payout on the result panel from
-- nothing, and the total in the corner from what it was. `coins` itself changes at
-- once; `shownCoins` is the number on screen, held still from the end of a flight
-- until its result panel opens.
local COUNT_SECONDS = 1.2
local resultHead, resultPayout, resultTime = { "", "" }, 0, 0
local resultCountStart = nil
local shownCoins, coinFrom, coinTarget, coinStart = 0, 0, 0, 0
local coinsHeld = false
local function countEase(t)
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end
local function writeResult(payoutShown)
	-- The title sits in the lit header, the story under it, and the payout in gold.
	resultText.Text = string.format(
		'<font size="23" color="#FFE6A8">%s</font>\n<font size="8"> </font>\n<font size="16" weight="medium">%s</font>\n<font size="8"> </font>\n<font size="25" color="#FFCD5A">+%d coins</font>   <font size="15" color="#B8C6E0">%d s in the air</font>',
		resultHead[1],
		resultHead[2],
		payoutShown,
		resultTime
	)
end

-- The camera's look at the animals arriving: set at the last drop-off, ended when the
-- board opens again.
local shot = nil
-- `toStrip`, `delivered` and `animals` say what goes in the logbook: where the plane
-- stopped, whether that was the drop-off, and which animals it had carried there.
local function finish(title, payout, detail, delay, toStrip, delivered, animals)
	mission.done = true
	local outcomes = {}
	for _, animal in animals do
		local name = animal.Name
		table.insert(outcomes, { Name = name, Mood = mission.request.Moods[name], Calm = mission.calm[name], Sick = mission.sick[name] == true })
	end
	coinsHeld = true
	logFlight(Logbook.entry(mission.request, toStrip, delivered, mission.elapsed, payout, outcomes))
	resultHead, resultPayout, resultTime = { title, detail }, payout, mission.elapsed
	writeResult(0)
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
	if views.dismiss then
		views.dismiss() -- a request accepted any other way than by the title's button
	end
	mission = idleMission()
	mission.phase = "outbound"
	mission.request = request
	mission.words = Requests.describe(Config, request)
	showLogbook(false)
	showHangar(false)
	mission.animals = request.Animals
	mission.waiting = table.clone(request.Animals)
	for _, animal in request.Animals do
		mission.calm[animal.Name] = Requests.startCalm(request.Moods[animal.Name])
		mission.said[animal.Name] = mission.calm[animal.Name]
	end
	state.loadBurn = 1
	showPanel(boardPanel, false)
	playSound("Click", 0.45)
	GuiService.SelectedObject = nil

	faceAlongRunway(stripsByName[request.Pickup].Center)

	placeCrates(request.Pickup, false, nil, mission.waiting)
	views.greet(request)
	say(string.format("%s %s waiting at %s. Take off when you are ready.", Requests.names(mission.animals), if #mission.animals > 1 then "are" else "is", town(request.Pickup)), 8)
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
	styleCard(card, reason.Color)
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
	local animals, scared = {}, 0
	for _, animal in request.Animals do
		table.insert(animals, string.format("%s %s the %s", kindIcon(animal.Kind), animal.Name, animal.Kind))
		scared += if request.Moods[animal.Name] == "scared" then 1 else 0
	end
	-- Three names fit at the usual size; a bigger group is set a little smaller.
	line(table.concat(animals, "\n"), Enum.Font.GothamBold, if #animals > 3 then 11 else 13, 48, Color3.fromRGB(255, 235, 190))
	local playful = #request.Animals - scared
	local mood
	if #request.Animals == 1 then
		mood = if scared == 1 then "Scared" else "Playful"
	elseif scared == 0 then
		mood = "All playful"
	elseif playful == 0 then
		mood = "All scared"
	else
		mood = string.format("%d scared, %d playful", scared, playful)
	end
	line(mood, Enum.Font.GothamMedium, 12, 16, Color3.fromRGB(255, 235, 190))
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
	-- What the plane can carry decides how many trips the request takes.
	line(
		string.format("%s, %d lb", if request.Trips > 1 then request.Trips .. " trips" else "One trip", request.Weight),
		Enum.Font.GothamBold,
		12,
		16,
		if request.Trips > 1 then Color3.fromRGB(255, 200, 90) else soft
	)
	line(string.format("Pays %d coins, up to +%d for speed", request.Pay, reason.BonusMax), Enum.Font.GothamBold, 13, 32, THEME.Gold)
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
	styleButton(accept)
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
	requests = Requests.roll(Config, rng, state.strip, weather, plane)
	-- A pilot with nothing in the logbook gets one easy request in calm weather. A
	-- forced seed (tests) keeps the usual board.
	if logbookLoaded and logbook.Flights == 0 and not player:GetAttribute("DebugSeed") then
		weather = FlightModel.calmWeather()
		requests = { Requests.firstFlight(Config, state.strip, plane) }
	end
	state.weather = weather
	mission = idleMission()
	player:SetAttribute("WeatherSeed", seed)
	drawStorm()
	clearAnimals()
	views.ungreet()
	resultShowAt = nil
	resultCountStart = nil
	coinsHeld = false
	showPanel(resultPanel, false)
	if shot and not shot.endAt then
		shot.endAt = os.clock()
	end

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
	showPanel(boardPanel, true)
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
		-- Load as much as the plane holds; anyone left over waits for the next trip.
		local load = Requests.trips(Config, mission.waiting, plane)[1]
		local left = {}
		for _, animal in mission.waiting do
			if not table.find(load, animal) then
				table.insert(left, animal)
			end
		end
		mission.waiting = left
		mission.aboard = load
		mission.cargo = #load
		mission.phase = "deliver"
		state.loadBurn = Requests.loadBurn(Config, load, plane)
		boardAnimals(load)
		local text = string.format("%s %s aboard.", Requests.names(load), if #load > 1 then "are" else "is")
		if #left > 0 then
			text ..= string.format(" No room for %s on this trip.", Requests.names(left))
		end
		local extra = math.round((state.loadBurn - 1) * 100)
		if extra >= 8 then
			text ..= string.format(" A heavy load: slower, and fuel goes %d%% faster.", extra)
		end
		say(string.format("%s Fly to %s.%s", text, town(request.Dropoff), windNote(request.Pickup, request.Dropoff)), 8)
	elseif os.clock() < loadingUntil then
		return -- the animals are still hopping aboard
	elseif FlightModel.takeoff(state) then
		mission.started = true
		armDestination()
		-- Going back for another load: the animals left behind are waiting at the pickup.
		if mission.phase == "outbound" and #mission.arrivals > 0 then
			placeCrates(request.Pickup, false, nil, mission.waiting)
		end
	end
end

actAction.Pressed:Connect(doAction)

-- Fuel against load. On the ground the pilot may ask for less than full tanks: the
-- plane is lighter, so it flies faster and burns less, with less to spare for a storm.
-- The choice lasts one take-off; every landing goes back to the fullest the load allows.
local updateFuelChoice
do
	local fuelAction = context:WaitForChild("Fuel")
	-- How full to fill the tanks, chosen on the ground: each press steps to the next level.
	local fuelButton = button("FuelButton", "TANKS FULL", UDim2.new(0.5, 250, 1, -70), UDim2.fromOffset(236, 64), Color3.fromRGB(60, 96, 150))
	fuelButton.TextSize = 14
	fuelButton.Visible = false
	fuelAction:WaitForChild("TouchBinding").UIButton = fuelButton
	local fuelChoice = 1
	local function fuelAllowed()
		return Requests.maxFuel(Config, mission.aboard, plane)
	end
	-- Not on a pilot's very first flight: one thing fewer to take in.
	local function fuelOffered()
		return state.mode == "parked" and mission.request ~= nil and not mission.done and logbook.Flights > 0
	end
	local function cycleFuel()
		if not fuelOffered() then
			return
		end
		local levels, allowed = Config.FuelLevels, fuelAllowed()
		local at = table.find(levels, math.min(fuelChoice, allowed)) or 1
		fuelChoice = levels[at % #levels + 1]
		if fuelChoice > allowed then
			fuelChoice = allowed
		end
		playSound("Click", 0.35)
	end
	fuelAction.Pressed:Connect(cycleFuel)
	-- Test hook: DebugFuel asks for a level outright.
	player:GetAttributeChangedSignal("DebugFuel"):Connect(function()
		local level = player:GetAttribute("DebugFuel")
		if typeof(level) == "number" and fuelOffered() then
			fuelChoice = math.min(level, fuelAllowed())
		end
	end)
	local FUEL_NAMES = { [1] = "FULL", [0.75] = "3/4", [0.5] = "HALF" }
	-- Keeps the model's weights and fuel level current, and the button's words.
	updateFuelChoice = function()
		state.weight = Requests.weightOf(Config, mission.aboard, plane)
		if state.mode ~= "parked" then
			fuelChoice = 1
			fuelButton.Visible = false
			return
		end
		local level = math.min(fuelChoice, fuelAllowed())
		state.fuelTarget = if fuelOffered() then level else 1
		fuelButton.Visible = fuelOffered()
		if not fuelButton.Visible then
			return
		end
		-- What this level is good for: seconds of cruise in clear air, and how much faster
		-- the plane leaves the ground than on full tanks.
		local probe = { weight = state.weight, fuel = Config.FuelCapacity * level }
		local seconds = probe.fuel / FlightModel.burnFactor(probe, flightCfg)
		local faster = FlightModel.speedFactor(probe, flightCfg)
		probe.fuel = Config.FuelCapacity
		faster = math.round((faster / FlightModel.speedFactor(probe, flightCfg) - 1) * 100)
		local words = string.format("TANKS %s: %d s", FUEL_NAMES[level] or string.format("%d%%", level * 100), seconds)
		if faster > 0 then
			words ..= string.format(", %d%% faster", faster)
		end
		local target = targetStrip()
		if target then
			local need = FlightModel.flatDistance(target.Center, state.pos) / (flightCfg.CruiseSpeed * FlightModel.speedFactor(state, flightCfg))
			if need >= 5 then -- not the strip the plane is standing on
			words ..= string.format("\n%s: about %d s", target.Town, need)
		end
		end
		fuelButton.Text = words
	end
end
player:GetAttributeChangedSignal("DebugAct"):Connect(doAction)
-- Puts the pilot in the plane the logbook says they fly. With the board open the
-- requests are dealt again, since what dispatch offers depends on the plane.
applyPlane = function()
	local to = Requests.planeNamed(Config, logbook.Plane)
	local changed = to ~= nil and to ~= plane
	if changed then
		buildPlane(to)
	end
	-- A new pilot's board may have been dealt before the logbook arrived to say so.
	local firstBoard = logbookLoaded and logbook.Flights == 0 and #requests ~= 1 and not player:GetAttribute("DebugSeed")
	if (changed or firstBoard) and mission and mission.phase == "board" then
		openBoard()
	end
end
applyPlane()

-- Test hook: setting DebugPick to a card's number accepts that request.
player:GetAttributeChangedSignal("DebugPick"):Connect(function()
	acceptRequest(player:GetAttribute("DebugPick"))
end)
-- Test hook: setting DebugSeed while the board is open deals it again from that seed.
player:GetAttributeChangedSignal("DebugSeed"):Connect(function()
	if mission.phase == "board" and player:GetAttribute("DebugSeed") then
		openBoard()
	end
end)

-- The plane has stopped at a strip. At the pickup the animals come over to be loaded.
-- At the drop-off the ones aboard are handed over: that completes the request, unless
-- more are still waiting at the pickup. Returns false at any other strip.
local function arrive(stripName, touchdown)
	local request = mission.request
	if stripName == request.Dropoff and mission.phase == "deliver" then
		local delivered = mission.aboard
		for _, animal in delivered do
			table.insert(mission.delivered, animal)
		end
		-- They hop out beside the plane, then go on to the shelter. The ones brought on
		-- an earlier trip are already there.
		placeCrates(stripName, true, "plane", mission.delivered, delivered)
		local strip = stripsByName[stripName]
		local shelterCentre = Vector3.zero
		staff[stripName].target = staffHome(strip, #animalEntries)
		for _, entry in animalEntries do
			local goal = shelterSpot(strip, entry.index, #animalEntries)
			shelterCentre += goal / #animalEntries
			if table.find(delivered, entry.animal) then
				entry.goal = goal
				entry.goalFacing = -FlightModel.right(strip.Yaw)
			else
				if entry.label then
					removeWorldLabel(entry.label)
					entry.label = nil
				end
				entry.spot = goal
				entry.facing = -FlightModel.right(strip.Yaw)
				poseAnimal(entry, goal, entry.facing, 1)
				labelAnimal(entry)
			end
		end
		for _, animal in delivered do
			local words, relaxed = Requests.arrival(request.Moods[animal.Name], mission.calm[animal.Name])
			table.insert(mission.arrivals, string.format("%s %s.", animal.Name, words))
			mission.relaxed += if relaxed then 1 else 0
		end
		mission.aboard = {}
		mission.cargo = 0
		state.loadBurn = 1
		if #mission.waiting > 0 then
			mission.phase = "outbound"
			say(string.format("%s %s %s here. Go back to %s for %s.", touchdown, Requests.names(delivered), if #delivered > 1 then "are" else "is", town(request.Pickup), Requests.names(mission.waiting)), 8)
			return true
		end
		local payout, bonus, penalty, care, cleanup = Requests.payout(Config, request, mission.elapsed, mission.rough, mission.relaxed, mission.sickCount)
		say(touchdown .. " " .. mission.words.done, Config.ReunionSeconds)
		local detail = string.format("%s\n%s\nTime bonus %d, care bonus %d, rough landings -%d.", mission.words.done, table.concat(mission.arrivals, " "), bonus, care, penalty)
		if cleanup > 0 then
			detail ..= string.format(" Cleaning the plane -%d.", cleanup)
		end
		finish("Delivered to " .. town(stripName), payout, detail, Config.ReunionSeconds, stripName, true, mission.delivered)
		-- The camera leaves the chase view for a spot beside the plane, looking at the
		-- animals: they face the plane, so this is where their faces can be seen. When
		-- they set off for the shelter it goes with them, and ends in front of them there.
		local centre, stepping = Vector3.zero, 0
		for _, entry in animalEntries do
			if entry.goal then
				centre += entry.spot
				stepping += 1
			end
		end
		if stepping > 0 and not GuiService.ReducedMotionEnabled then
			centre /= stepping
			local planeSpot = Vector3.new(state.parkPos.X, centre.Y, state.parkPos.Z)
			local across = centre - planeSpot
			if across.Magnitude > 1 then
				local toward = across.Unit
				local aside = Vector3.new(-toward.Z, 0, toward.X)
				shot = {
					start = os.clock(),
					mid = centre,
					offset = -toward * math.min(across.Magnitude - 10, 40) + aside * 10 + Vector3.new(0, 7, 0),
				}
				-- It ends out on the runway, square on to the shelter, where the parked van
				-- and the other buildings are off to the sides.
				shot.moveAt = os.clock() + 2.8
				shot.mid2 = shelterCentre
				shot.offset2 = -FlightModel.right(strip.Yaw) * 44 + Vector3.new(0, 8, 0)
			end
		end
		return true
	elseif stripName == request.Pickup and mission.phase == "outbound" then
		placeCrates(stripName, true, "previous", mission.waiting)
		local many = #mission.waiting > 1
		say(string.format("%s %s waiting: load %s.", touchdown, if many then "The animals are" else Requests.names(mission.waiting) .. " is", if many then "them" else "up"), 6)
		return true
	end
	return false
end

-- A rough arrival frightens whoever is aboard.
local function joltAnimals()
	for _, animal in mission.aboard do
		mission.calm[animal.Name] = Requests.jolt(Config, mission.calm[animal.Name])
	end
end

-- In the air, the animals aboard settle in clear air and are unsettled by a storm.
-- Now and then a line says how one of them is doing, when nothing else is being said.
local sickRandom = Random.new()
local function updateMoods(dt, input)
	if state.mode == "parked" then
		mission.handling = 0
		return
	end
	-- Smooth flying matters only while the pilot has the controls.
	local raw = if state.mode == "flying" then Requests.handling(Config, input.steer.Magnitude, state.boosting) else 0
	mission.handling += (raw - mission.handling) * math.min(1, dt / Config.Temperament.HandlingSeconds)
	local rough = mission.handling
	local upset = nil
	for _, animal in mission.aboard do
		local name = animal.Name
		local calm = Requests.settle(Config, mission.calm[name], dt, state.inStorm, rough)
		mission.calm[name] = calm
		if calm < 1 then
			upset = upset or name
		end
		if not mission.sick[name] and sickRandom:NextNumber() < Requests.sickChance(Config, calm, state.inStorm, rough) * dt then
			mission.sick[name] = true
			mission.sickCount += 1
			mission.said[name] = math.min(mission.said[name], 0.5)
			say(string.format("%s has been sick in the crate: -%d coins to clean up.", name, Config.Temperament.CleanupPenalty), 5)
		end
		local said = mission.said[name]
		if os.clock() > messageUntil then
			if calm >= 1 and said < 1 then
				mission.said[name] = 1
				say(name .. " has settled and is watching the clouds go by.", 4)
			elseif calm >= 0.5 and said < 0.5 then
				mission.said[name] = 0.5
				say(name .. " has stopped shaking.", 4)
			elseif state.inStorm and calm < 0.5 and said >= 0.5 then
				mission.said[name] = 0
				say("The storm has " .. name .. " shaking again.", 4)
			elseif state.inStorm and calm < 1 and said >= 1 then
				mission.said[name] = 0.5
				say(name .. " does not like the storm.", 4)
			end
		end
	end
	if upset and rough > Config.Temperament.RoughAbove and os.clock() > messageUntil and os.clock() > mission.warnedAt + 12 then
		mission.warnedAt = os.clock()
		say(string.format("Easy on the controls: %s is being thrown about.", upset), 4)
	end
end

-- Gives a treat to whichever animal aboard is most nervous.
local function giveTreat()
	if mission.done or #mission.aboard == 0 then
		return
	end
	local neediest = nil
	for _, animal in mission.aboard do
		local calm = mission.calm[animal.Name]
		if calm < 1 and (not neediest or calm < mission.calm[neediest.Name]) then
			neediest = animal
		end
	end
	if not neediest then
		say("Everyone aboard is relaxed. Save the treats.", 3)
	elseif mission.treats <= 0 then
		say("The treat bag is empty.", 3)
	else
		mission.treats -= 1
		local name = neediest.Name
		mission.calm[name] = Requests.treat(Config, mission.calm[name])
		mission.said[name] = math.max(mission.said[name], if mission.calm[name] >= 1 then 1 elseif mission.calm[name] >= 0.5 then 0.5 else 0)
		say(string.format("%s takes a treat and %s.", name, if mission.calm[name] >= 1 then "relaxes" elseif mission.calm[name] >= 0.5 then "stops shaking" else "calms a little"), 4)
	end
end
treatAction.Pressed:Connect(giveTreat)
player:GetAttributeChangedSignal("DebugTreat"):Connect(giveTreat)

local function handleEvent(event)
	local request = mission.request
	if event.name == "captured" then
		-- Tell the flight model where the plane goes next, so it parks facing that way.
		-- At the drop-off with the last of the animals there is nowhere next, and it turns round.
		local onward = nil
		if mission.phase == "outbound" and event.strip ~= request.Pickup then
			onward = request.Pickup
		elseif event.strip ~= request.Dropoff then
			onward = request.Dropoff
		elseif #mission.waiting > 0 then
			onward = request.Pickup -- back for the rest
		end
		state.destination = if onward then stripsByName[onward].Center else nil
		say(if event.smooth then "On the path. Landing assist has it." else "Off the path. Landing assist has it, but it will be rough.", 4)
	elseif event.name == "landed" then
		local touchdown = "Smooth landing."
		if not event.smooth then
			mission.rough += 1
			joltAnimals()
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
			joltAnimals()
			local onward = if mission.phase == "outbound" then request.Dropoff elseif #mission.waiting > 0 then request.Pickup else nil
			faceAlongRunway(if onward then stripsByName[onward].Center else nil)
			arrive(event.strip, string.format("Out of fuel, but you glided in: -%d coins.", Config.RoughLandingPenalty))
		elseif mission.cargo > 0 then
			local safe = string.format("%s %s safe at %s.", Requests.names(mission.aboard), if #mission.aboard > 1 then "are" else "is", where)
			placeCrates(event.strip, true, "plane", mission.aboard)
			say(safe, Config.ReunionSeconds)
			finish("Out of fuel: glided to " .. where, Config.FuelOutPayoutWithCargo, safe .. "\nReduced payout.", Config.ReunionSeconds, event.strip, false, mission.aboard)
		else
			finish("Out of fuel: glided to " .. where, Config.FuelOutPayoutEmpty, "You glided in before reaching the animals.", 0, event.strip, false, {})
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
	-- Seconds of cruise left with what is aboard: a loaded plane burns faster.
	local endurance = state.fuel / FlightModel.burnFactor(state, flightCfg)
	fuelText.Text = string.format("FUEL %d s", math.ceil(endurance))

	local target = targetStrip()
	local eta = 0
	if target then
		local toTarget = target.Center - state.pos
		local distance = FlightModel.flatDistance(target.Center, state.pos)
		-- Time to the target at cruise speed, allowing for the wind along that line.
		local windAlong = if distance > 1 then weather.wind:Dot(Vector3.new(toTarget.X, 0, toTarget.Z).Unit) else 0
		eta = distance / math.max(20, flightCfg.CruiseSpeed * FlightModel.speedFactor(state, flightCfg) + windAlong)
		targetText.Text = string.format("%s: %d studs, about %d s", target.Town:upper(), distance, eta)
	else
		targetText.Text = ""
	end

	if state.mode == "flying" and target then
		if state.inStorm then
			warnText.Text = string.format("IN THE STORM: slower, and fuel burns %s times as fast", tostring(weather.burnFactor or Config.Storm.BurnFactor))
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
		showPanel(resultPanel, true)
		resultCountStart = os.clock() + 0.35
		coinsHeld = false
	end
	local now = os.clock()
	if resultCountStart then
		local t = (now - resultCountStart) / COUNT_SECONDS
		writeResult(math.floor(resultPayout * countEase(t) + 0.5))
		if t >= 0 and not soundFlags.counting and resultPayout > 0 then
			soundFlags.counting = true
			playSound("Coins", 0.5)
		end
		if t >= 1 then
			resultCountStart = nil
			if soundFlags.counting then
				playSound("Chime", 0.4)
			end
			soundFlags.counting = false
		end
	end
	if not coinsHeld then
		if coinTarget ~= coins then
			coinFrom, coinTarget, coinStart = shownCoins, coins, math.max(now, resultCountStart or now)
		end
		shownCoins = coinFrom + (coinTarget - coinFrom) * countEase((now - coinStart) / COUNT_SECONDS)
	end

	local cargoLine = ""
	if mission.request and not mission.done then
		if #mission.aboard > 0 then
			local aboard = {}
			for _, animal in mission.aboard do
				table.insert(aboard, string.format("%s (%s)", animal.Name, moodWord(animal)))
			end
			cargoLine = "Aboard: " .. table.concat(aboard, ", ")
		end
		if #mission.waiting > 0 then
			cargoLine ..= (if cargoLine ~= "" then "\n" else "") .. "Waiting: " .. Requests.names(mission.waiting)
		end
	end
	statusText.Text = string.format("Coins %d\nTime %d s, bonus %d\nWind %d, blowing north\n%s", math.floor(shownCoins + 0.5), mission.elapsed, timeBonus(), -weather.wind.Z, cargoLine)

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
			entry.screenX, entry.screenY = point.X, point.Y
			table.insert(labelQueue, entry)
		end
	end
	-- Labels that would land on top of each other are stacked upward instead, the
	-- lowest one keeping its place.
	table.sort(labelQueue, function(a, b)
		return a.screenY > b.screenY
	end)
	for index, entry in labelQueue do
		local moved = true
		while moved do
			moved = false
			for other = 1, index - 1 do
				local below = labelQueue[other]
				local gap = ((entry.height or 18) + (below.height or 18)) / 2
				if math.abs(entry.screenX - below.screenX) < 140 and math.abs(entry.screenY - below.screenY) < gap then
					entry.screenY = below.screenY - gap
					moved = true
				end
			end
		end
		entry.label.Position = UDim2.fromOffset(entry.screenX, entry.screenY)
	end
	table.clear(labelQueue)

	mapPlane.Position = mapPoint(state.pos)
	mapPlane.Rotation = -math.deg(state.yaw)
	rangeRing.Position = mapPoint(state.pos)
	local rangePixels = endurance * flightCfg.CruiseSpeed * 2 * mapScale
	rangeRing.Size = UDim2.fromOffset(rangePixels, rangePixels)

	boostButton.Visible = state.mode == "flying"
	treatButton.Visible = #mission.aboard > 0 and not mission.done
	treatButton.Text = string.format("TREAT\n%d left", mission.treats)
	treatButton.BackgroundTransparency = if mission.treats > 0 then 0.1 else 0.6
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

-- The storm's look: the day darkens and loses its colour, the air thickens, rain
-- streams past the plane, and now and then the cloud lights up. It all fades in and
-- out with the storm, over the clear-day look set by studio/build_lighting.luau.
local Lighting = game:GetService("Lighting")
local stormGrade = new("ColorCorrectionEffect", { Name = "StormGrade" }, Lighting)
local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
local clearDensity = if atmosphere then atmosphere.Density else 0
local clearHaze = if atmosphere then atmosphere.Haze else 0
local stormLook = 0 -- 0 in clear air, 1 deep in the storm
local flash, nextFlash = 0, 0
local rainRandom = Random.new()
local rain = {}
for index = 1, 56 do
	rain[index] = {
		part = new("Part", {
			Name = "Rain",
			Size = Vector3.new(0.16, 0.16, 6),
			Color = Color3.fromRGB(205, 218, 238),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}, world),
	}
end

local function updateWeatherLook(dt)
	local target = if state.inStorm then 1 else 0
	if target == 0 and stormLook == 0 then
		return
	end
	stormLook += (target - stormLook) * math.min(1, 1.6 * dt)
	if target == 0 and stormLook < 0.01 then
		stormLook = 0
	end

	-- One soft flash every so often, never a flicker, and none at all for players
	-- who have asked for reduced motion.
	local now = os.clock()
	if state.inStorm and not GuiService.ReducedMotionEnabled then
		if now >= nextFlash then
			if nextFlash > 0 then
				flash = 1
			end
			nextFlash = now + rainRandom:NextNumber(6, 12)
		end
	else
		nextFlash = 0
	end
	flash = math.max(0, flash - 3.5 * dt)

	stormGrade.Brightness = (-0.1 + 0.2 * flash) * stormLook
	stormGrade.Contrast = 0.06 * stormLook
	stormGrade.Saturation = -0.38 * stormLook
	stormGrade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(194, 206, 228), stormLook)
	if atmosphere then
		atmosphere.Density = clearDensity + 0.2 * stormLook
		atmosphere.Haze = clearHaze + 1.2 * stormLook
	end

	-- Rain falls with the wind; seen from a moving plane it streaks back past the wings.
	local fall = Vector3.new(0, -150, 0) + weather.wind
	local past = fall - state.vel
	local pastDir = if past.Magnitude > 1 then past.Unit else -Vector3.yAxis
	local side = pastDir:Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	local up = side:Cross(pastDir)
	local length = 5 + past.Magnitude * 0.035
	for _, drop in rain do
		if stormLook == 0 then
			drop.part.Transparency = 1
			drop.pos = nil
			continue
		end
		local rel = if drop.pos then drop.pos + fall * dt - state.pos else nil
		if not rel or rel:Dot(pastDir) > 70 or rel.Magnitude > 190 then
			rel = -pastDir * rainRandom:NextNumber(if rel then 110 else -60, 170)
				+ side * rainRandom:NextNumber(-75, 75)
				+ up * rainRandom:NextNumber(-45, 55)
		end
		drop.pos = state.pos + rel
		drop.part.Size = Vector3.new(0.16, 0.16, length)
		drop.part.CFrame = CFrame.lookAt(drop.pos, drop.pos + pastDir)
		drop.part.Transparency = 1 - 0.5 * stormLook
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

---------------------------------------------------------------------------
-- The first-flight guide: a small card under the minimap that walks a new pilot
-- through one rescue, a step at a time. It follows what the pilot is doing rather
-- than making them wait, shows only until the first flight is in the logbook, and
-- can be skipped.
---------------------------------------------------------------------------

local coach = new("Frame", {
	Name = "Coach",
	Position = UDim2.fromOffset(16, 56 + map.Size.Y.Offset + 8),
	Size = UDim2.fromOffset(150, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = THEME.Panel,
	BackgroundTransparency = 0.08,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 6,
}, gui)
new("UICorner", { CornerRadius = UDim.new(0, 10) }, coach)
new("UIStroke", { Color = THEME.Gold, Thickness = 1.5, Transparency = 0.3 }, coach)
new("UIPadding", { PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, coach)
new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, coach)
local function coachLine(order, font, size, color)
	return new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = font,
		TextSize = size,
		TextColor3 = color,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		LayoutOrder = order,
		ZIndex = 7,
	}, coach)
end
local coachTitle = coachLine(1, Enum.Font.GothamBold, 11, THEME.Gold)
local coachText = coachLine(2, Enum.Font.GothamMedium, 13, Color3.new(1, 1, 1))
local coachSkip = new("TextButton", {
	Name = "Skip",
	Size = UDim2.new(1, 0, 0, 22),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	TextSize = 11,
	TextColor3 = Color3.fromRGB(170, 182, 204),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Skip the guide",
	LayoutOrder = 3,
	ZIndex = 7,
}, coach)
-- off: skipped, or finished. latched: the guided flight is under way, so stay with it
-- to the end. shown: the words on the card now. tips: the one-line tips already given.
local coachState = { off = false, latched = false, shown = nil, steps = 6, tips = {}, tip = nil, tipUntil = 0 }
coachSkip.Activated:Connect(function()
	if coachState.tip then
		coachState.tipUntil = 0 -- "Got it"
	else
		coachState.off = true
	end
end)
-- A gold outline that pulses round whatever the guide is talking about.
coachState.glow = new("Frame", {
	Name = "CoachGlow",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, 10, 1, 10),
	BackgroundTransparency = 1,
	Active = false,
	Visible = false,
	ZIndex = 30,
})
new("UICorner", { CornerRadius = UDim.new(0, 16) }, coachState.glow)
new("UIStroke", { Color = THEME.Gold, Thickness = 3 }, coachState.glow)

-- Which step the pilot is on, and what to say about it.
coachState.step = function()
	if coachState.off or not logbookLoaded or (logbook.Flights > 0 and not coachState.latched) then
		return nil
	end
	local request = mission.request
	if mission.phase == "board" then
		if logbook.Flights > 0 then
			coachState.off = true
			return nil
		end
		if #requests == 1 then
			return 1, "Welcome, pilot. Dispatch has an easy first job for you. Choose the card to accept it.", "card"
		end
		return 1, "Welcome, pilot. Dispatch has animals that need a flight. Read the cards and choose one to accept.", "card"
	elseif not request then
		return nil
	end
	coachState.latched = true
	if mission.done then
		return coachState.steps + 1, "Well done. That flight is in your logbook. Coins buy bigger planes in the Hangar."
	end
	local input = UserInputService.PreferredInput
	local outbound = mission.phase == "outbound"
	local goal = stripsByName[if outbound then request.Pickup else request.Dropoff]
	if state.mode == "parked" then
		if outbound and state.strip == request.Pickup then
			return 5, "Press Load animals. They will hop aboard.", "act"
		end
		local steer = if input == Enum.PreferredInput.Touch
			then "drag anywhere on the screen"
			elseif input == Enum.PreferredInput.Gamepad then "use the left stick"
			else "use W A S D or the arrow keys"
		return if outbound then 2 else 6, string.format("Press Take off for %s. To steer, %s.", goal.Town, steer), "act"
	elseif FlightModel.flatDistance(goal.Center, state.pos) < 1300 then
		return if outbound then 4 else 6, string.format("To land at %s, come down low and fly through the gates to the runway. The plane sets down by itself. Lined up means a smooth landing.", goal.Town)
	elseif outbound then
		return 3, string.format("Follow the gold marker to %s. The fuel bar is your range, and storms drain it faster.", goal.Town)
	end
	return 6, string.format("Fly gently to %s: animals settle in smooth air. If one is scared, press Treat.", goal.Town)
end

-- After the guided flight, a few one-line tips, each given once, the first time it is
-- of use, to pilots with only a handful of flights.
coachState.pick = function()
	local now = os.clock()
	if coachState.tip and now < coachState.tipUntil then
		return coachState.tip
	end
	coachState.tip = nil
	if not logbookLoaded or logbook.Flights > 3 or not mission.request or mission.done then
		return nil
	end
	local input = UserInputService.PreferredInput
	local function how(touch, pad, keys)
		return if input == Enum.PreferredInput.Touch then touch elseif input == Enum.PreferredInput.Gamepad then pad else keys
	end
	local seen = coachState.tips
	local id, text
	if not seen.treat and state.mode == "flying" and mission.treats > 0 then
		for _, animal in mission.aboard do
			if mission.calm[animal.Name] < 0.5 then
				id, text = "treat", string.format("%s is scared. %s to give a treat.", animal.Name, how("Tap Treat", "Press Y", "Press T"))
				break
			end
		end
	end
	if not id and logbook.Flights >= 1 then
		if not seen.tanks and state.mode == "parked" then
			id, text = "tanks", how("Tap Tanks", "Press B", "Press F") .. " to carry less fuel on a short hop: the plane flies faster, with less to spare for a storm."
		elseif not seen.cockpit and state.mode == "flying" then
			id, text = "cockpit", how("Tap Cockpit", "Press D-pad up", "Press V") .. " to fly from the pilot's seat."
		end
	end
	if not id then
		return nil
	end
	seen[id] = true
	coachState.tip, coachState.tipUntil = text, now + 9
	return text
end

local function updateCoach()
	local step, text, target = coachState.step()
	local tip = nil
	if not step then
		tip = coachState.pick()
		text = tip
	end
	coach.Visible = text ~= nil
	-- The outline goes round the request board, or the button the step is about.
	local glowOn = if target == "card" then boardPanel elseif target == "act" and actButton.Visible then actButton else nil
	if coachState.glow.Parent ~= glowOn then
		coachState.glow.Parent = glowOn
		-- Inside the board's edge, which clips; outside a button's.
		coachState.glow.Size = if glowOn == boardPanel then UDim2.new(1, -6, 1, -6) else UDim2.new(1, 10, 1, 10)
	end
	coachState.glow.Visible = glowOn ~= nil
	if glowOn and not GuiService.ReducedMotionEnabled then
		coachState.glow.UIStroke.Transparency = 0.3 + 0.35 * math.sin(os.clock() * 5)
	end
	if not text then
		if coachState.shown then
			coachState.shown = nil
			player:SetAttribute("CoachStep", 0)
			player:SetAttribute("CoachTip", "")
		end
		return
	end
	-- Narrow beside the request board, wider once the view is clear. It sits under the
	-- minimap, except on a short screen, where the message line runs through there: then
	-- it goes under the status lines on the right.
	local width = if mission.phase == "board" then 150 else 250
	if coach.Size.X.Offset ~= width then
		coach.Size = UDim2.fromOffset(width, 0)
	end
	local short = mission.phase ~= "board" and workspace.CurrentCamera.ViewportSize.Y / hudScale.Scale < 560
	local position = if short
		then UDim2.new(1, -16, 0, 56 + math.ceil(statusText.TextBounds.Y / hudScale.Scale) + 10) -- TextBounds is in screen pixels
		else UDim2.fromOffset(16, 56 + map.Size.Y.Offset + 8)
	if coach.Position ~= position then
		coach.AnchorPoint = Vector2.new(if short then 1 else 0, 0)
		coach.Position = position
	end
	if coachState.shown ~= text then
		coachState.shown = text
		coachTitle.Text = if tip
			then "TIP"
			elseif step > coachState.steps then "FIRST FLIGHT: DONE"
			else string.format("FIRST FLIGHT: %d OF %d", step, coachState.steps)
		coachText.Text = text
		coachSkip.Text = if tip then "Got it" else "Skip the guide"
		coachSkip.Visible = tip ~= nil or step <= coachState.steps
		player:SetAttribute("CoachStep", step or 0)
		player:SetAttribute("CoachTip", tip or "")
	end
end

---------------------------------------------------------------------------
-- Views: the title screen, the hangar's camera, and the view from the pilot's seat
---------------------------------------------------------------------------
-- In a function of its own: the script is near Luau's limit of 200 locals in one scope.
;(function()
	local viewAction = context:WaitForChild("View")
	local interior = workspace:FindFirstChild("HangarInterior")
	local pad = interior and interior:FindFirstChild("Pad")
	local hangarCamera = interior and interior:FindFirstChild("Camera")

	views.refresh = function()
		local menus = views.splash or views.hangar
		gui.Enabled = not menus
		fullGui.Enabled = not menus
	end

	-- Title screen: the plane on the apron at Gull Harbor, the camera drifting round it.
	local splash = new("CanvasGroup", {
		Name = "Splash",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 30,
	}, views.gui)
	local function titleText(name, text, y, height, size, color, font)
		local label = new("TextLabel", {
			Name = name,
			Text = text,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, y),
			Size = UDim2.fromOffset(760, height),
			BackgroundTransparency = 1,
			Font = font,
			TextSize = size,
			TextColor3 = color,
			ZIndex = 31,
		}, splash)
		new("UIStroke", { Color = Color3.fromRGB(14, 26, 48), Thickness = 2.5, Transparency = 0.15 }, label)
		return label
	end
	titleText("Title", "RESCUE FLIGHT", 34, 70, 66, Color3.new(1, 1, 1), Enum.Font.GothamBlack)
	titleText("Tagline", "Volunteer pilots. Animals who need a lift.", 104, 28, 20, THEME.Gold, Enum.Font.GothamBold)
	local fly = new("TextButton", {
		Name = "Fly",
		Text = "FLY",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -44),
		Size = UDim2.fromOffset(250, 68),
		BackgroundColor3 = Color3.fromRGB(50, 140, 80),
		Font = Enum.Font.GothamBold,
		TextSize = 28,
		TextColor3 = Color3.new(1, 1, 1),
		ZIndex = 31,
	}, splash)
	new("UICorner", { CornerRadius = UDim.new(0, 14) }, fly)
	styleButton(fly)
	views.splash = true
	local splashStart, splashEnd = os.clock(), nil
	views.dismiss = function()
		if not views.splash then
			return
		end
		views.splash = false
		splashEnd = os.clock()
		playSound("Click", 0.45)
		views.refresh()
		local tween = TweenService:Create(splash, TweenInfo.new(0.5), { GroupTransparency = 1 })
		tween.Completed:Connect(function()
			splash.Visible = false
		end)
		tween:Play()
	end
	fly.Activated:Connect(views.dismiss)
	actAction.Pressed:Connect(views.dismiss)
	player:GetAttributeChangedSignal("DebugSplash"):Connect(views.dismiss)
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = fly
	end
	views.refresh()

	-- Cockpit: a button swaps the chase camera for the pilot's seat while in the air.
	-- The airframe is hidden from inside, and an instrument panel is drawn across the
	-- foot of the screen, under the HUD's buttons.
	local viewButton = button("ViewButton", "Cockpit", UDim2.new(0.5, 206, 0, 67), UDim2.fromOffset(96, 30), Color3.fromRGB(60, 96, 150))
	viewButton.TextSize = 13
	viewButton:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 8)
	viewButton.Visible = false
	viewAction:WaitForChild("TouchBinding").UIButton = viewButton
	local function toggleView()
		if views.splash or mission.phase == "board" or mission.done then
			return
		end
		views.inside = not views.inside
		playSound("Click", 0.35)
	end
	viewAction.Pressed:Connect(toggleView)
	-- Test hook: DebugView puts the pilot inside (true) or outside (false).
	player:GetAttributeChangedSignal("DebugView"):Connect(function()
		views.inside = player:GetAttribute("DebugView") == true
	end)

	local panel = new("CanvasGroup", {
		Name = "Cockpit",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 0,
	}, fullGui)
	-- Taller than the screen shows, so that only its rounded top is seen.
	local dash = new("Frame", {
		Name = "Dash",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.76),
		Size = UDim2.fromScale(1.16, 0.5),
		BackgroundColor3 = Color3.fromRGB(30, 32, 38),
		BorderSizePixel = 0,
	}, panel)
	new("UICorner", { CornerRadius = UDim.new(0.3, 0) }, dash)
	new("UIStroke", { Color = Color3.fromRGB(96, 102, 114), Thickness = 3 }, dash)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(120, 120, 130)) }, dash)
	local dials = {}
	local function dial(name, x)
		local face = new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, 0.25),
			Size = UDim2.fromScale(0.36, 0.36),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BackgroundColor3 = Color3.fromRGB(10, 12, 16),
			BorderSizePixel = 0,
		}, dash)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, face)
		new("UIStroke", { Color = Color3.fromRGB(150, 156, 168), Thickness = 2 }, face)
		local holder = new("Frame", { Name = "Needle", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, face)
		new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.08),
			Size = UDim2.fromScale(0.045, 0.42),
			BackgroundColor3 = Color3.fromRGB(240, 120, 60),
			BorderSizePixel = 0,
		}, holder)
		new("TextLabel", {
			Name = "Label",
			Text = name:upper(),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.56),
			Size = UDim2.fromScale(0.9, 0.14),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextColor3 = Color3.fromRGB(150, 160, 176),
		}, face)
		local value = new("TextLabel", {
			Name = "Value",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.7),
			Size = UDim2.fromScale(0.7, 0.2),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextColor3 = Color3.new(1, 1, 1),
		}, face)
		dials[name] = { needle = holder, value = value }
	end
	dial("Speed", 0.33)
	dial("Heading", 0.5)
	dial("Height", 0.67)

	local hidden = false
	views.apply = function(view, fieldOfView, dt, planeCFrame)
		local now = os.clock()
		local still = GuiService.ReducedMotionEnabled

		-- The pilot's seat, in the air only: on the ground the outside view shows the animals.
		local want = if views.inside and state.mode ~= "parked" and not shot then 1 else 0
		views.weight += (want - views.weight) * math.min(1, 6 * dt)
		local weight = views.weight
		if math.abs(weight - want) < 0.01 then
			weight = want
		end
		panel.Visible = weight > 0.02
		panel.GroupTransparency = 1 - weight
		if weight > 0.02 then
			local seat = planeCFrame * CFrame.new(0, 1.8, -3) * CFrame.Angles(math.rad(-3), 0, 0)
			if still then
				seat = CFrame.new(seat.Position) * CFrame.Angles(0, state.yaw, 0)
			end
			view = view:Lerp(seat, weight)
			fieldOfView += (78 - fieldOfView) * weight
			local heading = (math.deg(-state.yaw) % 360 + 360) % 360
			dials.Speed.needle.Rotation = -135 + 270 * math.clamp(state.speed / 160, 0, 1)
			dials.Speed.value.Text = string.format("%d", state.speed)
			dials.Heading.needle.Rotation = heading
			dials.Heading.value.Text = string.format("%03d", math.round(heading) % 360)
			dials.Height.needle.Rotation = -135 + 270 * math.clamp(state.pos.Y / Config.MaxAlt, 0, 1)
			dials.Height.value.Text = string.format("%d", state.pos.Y)
		end
		local hide = weight > 0.5
		if hide ~= hidden then
			hidden = hide
			for _, entry in planeParts do
				-- All but the propeller's blur, which is seen ahead through the windscreen.
				if not entry.disc then
					entry.part.LocalTransparencyModifier = if hide then 1 else 0
				end
			end
		end
		viewButton.Visible = mission.phase ~= "board" and not mission.done and logbook.Flights > 0 -- not on the first flight
		viewButton.Text = if views.inside then "Chase view" else "Cockpit"

		-- Title screen, easing back to the chase view once Fly is pressed.
		if views.splash or (splashEnd and now - splashEnd < 1.4) then
			local angle = math.rad(38) + (if still then 0 else (now - splashStart) * 0.05)
			local centre = state.pos + Vector3.new(0, 2, 0)
			local from = centre + Vector3.new(-math.sin(angle) * 44, 8, -math.cos(angle) * 44)
			local held = if views.splash then 1 else 1 - countEase((now - splashEnd) / 1.4)
			view = view:Lerp(CFrame.lookAt(from, centre), held)
			fieldOfView += (52 - fieldOfView) * held
		end

		-- The hangar: the plane on show turns slowly on its mark.
		if views.hangar and pad and hangarCamera then
			view = hangarCamera.CFrame
			fieldOfView = 55
			local turn = math.rad(205) + (if still then 0 else now * 0.22)
			local base = CFrame.new(pad.Position + Vector3.new(0, pad.Size.Y / 2 + 2.9, 0)) * CFrame.Angles(0, turn, 0)
			for _, entry in views.display or {} do
				entry.part.CFrame = base * entry.offset
			end
		end
		return view, fieldOfView
	end
end)()

---------------------------------------------------------------------------
-- Life around the airfields: the beacon, flags, gulls, and the rescue van
---------------------------------------------------------------------------
;(function()
	local beacons, flags, vans = {}, {}, {}
	for _, strip in Config.Strips do
		local airfield = greyBox:WaitForChild(strip.Name):FindFirstChild("Airfield")
		if airfield then
			for _, item in airfield:GetChildren() do
				if item.Name == "BeaconLamp" and item:GetAttribute("Pivot") then
					table.insert(beacons, item)
				elseif item.Name == "Flag" and item:GetAttribute("Pivot") then
					table.insert(flags, { part = item, band = item:FindFirstChild("FlagBand"), phase = strip.Yaw * 3 })
				elseif item.Name == "Van" and item:GetAttribute("Home") and item:GetAttribute("Away") then
					local home = item:GetAttribute("Home")
					local parts, offsets = {}, {}
					for _, piece in item:GetChildren() do
						if piece:IsA("BasePart") then
							table.insert(parts, piece)
							table.insert(offsets, home:ToObjectSpace(piece.CFrame))
						end
					end
					table.insert(vans, { strip = strip, home = home, away = item:GetAttribute("Away"), parts = parts, offsets = offsets, at = 1, shown = 1 })
				end
			end
		end
	end

	-- A few gulls wheeling over the water off the end of the home strip.
	local gulls = {}
	local home = Config.Strips[1]
	local gullColor = Color3.fromRGB(245, 245, 240)
	for index = 1, 5 do
		local gull = { radius = 60 + index * 14, height = 48 + index * 5, speed = 0.22 + index * 0.03, phase = index * 1.3, parts = {} }
		for piece, size in { Vector3.new(0.9, 0.7, 2.6), Vector3.new(3.2, 0.15, 1.1), Vector3.new(3.2, 0.15, 1.1) } do
			gull.parts[piece] = new("Part", {
				Name = "Gull",
				Size = size,
				Color = if piece == 1 then gullColor else Color3.fromRGB(200, 204, 210),
				Material = Enum.Material.SmoothPlastic,
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			}, world)
		end
		table.insert(gulls, gull)
	end
	local gullCentre = home.Center - FlightModel.right(home.Yaw) * 230 + FlightModel.forward(home.Yaw) * 120

	local moved, targets = {}, {}
	local inner = views.apply
	views.apply = function(view, fieldOfView, dt, planeCFrame)
		local now = os.clock()
		local still = GuiService.ReducedMotionEnabled
		table.clear(moved)
		table.clear(targets)
		if not still then
			for _, lamp in beacons do
				table.insert(moved, lamp)
				table.insert(targets, lamp:GetAttribute("Pivot") * CFrame.Angles(0, now * 2.2, 0))
			end
			-- A flag streams downwind from its pole, hangs in a calm, and ripples.
			local wind = weather.wind
			local strength = math.clamp(wind.Magnitude / 16, 0, 1)
			local along = if wind.Magnitude > 0.5 then wind.Unit else Vector3.xAxis
			for _, flag in flags do
				local pivot = flag.part:GetAttribute("Pivot")
				local ripple = math.sin(now * 5 + flag.phase) * 0.18 * (0.3 + strength)
				local level = CFrame.lookAt(pivot, pivot + along) * CFrame.Angles(0, math.rad(90) + ripple, 0)
				local at = level * CFrame.Angles(0, 0, -math.rad(72 * (1 - strength))) * CFrame.new(flag.part.Size.X / 2, 0, 0)
				table.insert(moved, flag.part)
				table.insert(targets, at)
				if flag.band then
					table.insert(moved, flag.band)
					table.insert(targets, at)
				end
			end
			for _, gull in gulls do
				local angle = now * gull.speed + gull.phase
				local centre = gullCentre + Vector3.new(math.cos(angle) * gull.radius, gull.height + math.sin(now * 0.4 + gull.phase) * 4, math.sin(angle) * gull.radius)
				local heading = Vector3.new(-math.sin(angle), 0, math.cos(angle))
				local body = CFrame.lookAt(centre, centre + heading) * CFrame.Angles(0, 0, -0.35)
				local flap = math.sin(now * 6 + gull.phase) * 0.55
				table.insert(moved, gull.parts[1])
				table.insert(targets, body)
				for side = -1, 1, 2 do
					table.insert(moved, gull.parts[if side < 0 then 2 else 3])
					table.insert(targets, body * CFrame.new(side * 0.4, 0.2, 0) * CFrame.Angles(0, 0, side * flap) * CFrame.new(side * 1.6, 0, 0))
				end
			end
		end
		-- The rescue van waits up the apron while animals are on their way to its strip,
		-- and drives down to the shelter as the plane comes in with them.
		local request = mission.request
		for _, van in vans do
			local coming = request ~= nil and mission.phase == "deliver" and request.Dropoff == van.strip.Name and state.mode == "flying"
			local far = FlightModel.flatDistance(state.pos, van.strip.Center)
			if coming and far > 1500 then
				van.at = 0 -- too far off to be seen moving
			elseif not coming or far < 900 then
				van.at = math.min(1, van.at + dt / 5)
			end
			local eased = if still then math.round(van.at) else van.at * van.at * (3 - 2 * van.at)
			if eased ~= van.shown then
				van.shown = eased
				local where = van.away:Lerp(van.home, eased)
				for index, piece in van.parts do
					table.insert(moved, piece)
					table.insert(targets, where * van.offsets[index])
				end
			end
		end
		if #moved > 0 then
			workspace:BulkMoveTo(moved, targets, Enum.BulkMoveMode.FireCFrameChanged)
		end
		return inner(view, fieldOfView, dt, planeCFrame)
	end
end)()

RunService:BindToRenderStep("RescueFlight", Enum.RenderPriority.Camera.Value + 1, function(dt)
	dt = math.min(dt, 0.1)
	local input = readInput()
	updateFuelChoice()
	FlightModel.step(state, input, dt, flightCfg)
	updateMoods(dt, input)

	-- The tyres chirp as the wheels meet the runway: harder after a rough approach.
	local wheelsDown = state.mode == "landing" and state.pos.Y <= Config.GroundY + 0.05
	if wheelsDown and not soundFlags.wheelsDown then
		local smooth = state.land and state.land.smooth
		playSound("Touchdown", if smooth then 0.3 else 0.6, if smooth then 1.1 else 0.9)
	end
	soundFlags.wheelsDown = wheelsDown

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

	-- The propeller turns whenever the plane is moving or has a flight under way, and
	-- slows to a stop at the board.
	local running = state.mode ~= "parked" or (mission.phase ~= "board" and not mission.done)
	propSpeed += ((if running then 1 else 0) - propSpeed) * math.min(1, 2 * dt)
	propAngle = (propAngle + propSpeed * 28 * dt) % (2 * math.pi)
	local planeCFrame = FlightModel.cframe(state)
	for _, entry in planeParts do
		if entry.spin then
			entry.part.CFrame = planeCFrame * entry.offset * CFrame.Angles(0, 0, propAngle)
			entry.part.Transparency = 0.75 * propSpeed
		elseif entry.disc then
			entry.part.CFrame = planeCFrame * entry.offset
			entry.part.Transparency = 1 - 0.22 * propSpeed
		else
			entry.part.CFrame = planeCFrame * entry.offset
		end
	end
	updateStreaks(dt)
	updateWeatherLook(dt)
	updateAnimals(dt)
	updateStaff(dt)
	updateSound(dt)
	updateCoach()

	camYaw += FlightModel.angleDiff(state.yaw, camYaw) * math.min(1, 4 * dt)
	local back = FlightModel.forward(camYaw)
	local camPos = state.pos - back * 48 + Vector3.new(0, 16, 0)
	if state.inStorm then
		camPos += Vector3.new(shakeRandom:NextNumber(-1, 1), shakeRandom:NextNumber(-1, 1), shakeRandom:NextNumber(-1, 1)) * 0.6
	end
	local view = CFrame.lookAt(camPos, state.pos + back * 25)
	local fieldOfView = if state.boosting then 80 else 70
	if shot then
		-- Eases out of the chase view, drifts slowly round the animals, and eases back
		-- once the board is open again.
		local now = os.clock()
		local weight = countEase((now - shot.start) / 1.8)
		if shot.endAt then
			weight *= 1 - countEase((now - shot.endAt) / 0.9)
		end
		if shot.endAt and now - shot.endAt > 0.9 then
			shot = nil
		else
			local mid, offset = shot.mid, shot.offset
			if shot.moveAt then
				local along = countEase((now - shot.moveAt) / 3.4)
				mid = mid:Lerp(shot.mid2, along)
				offset = offset:Lerp(shot.offset2, along)
			end
			local turn = math.rad(math.min(-5 + 1.2 * (now - shot.start), 7))
			local from = mid + CFrame.Angles(0, turn, 0) * offset
			view = view:Lerp(CFrame.lookAt(from, mid), weight)
			fieldOfView = 70 - 14 * weight
		end
	end
	view, fieldOfView = views.apply(view, fieldOfView, dt, planeCFrame)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = view
	camera.FieldOfView = camera.FieldOfView + (fieldOfView - camera.FieldOfView) * math.min(1, 3 * dt)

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
		player:SetAttribute("Aboard", #mission.aboard)
		player:SetAttribute("Treats", mission.treats)
		player:SetAttribute("LogFlights", logbook.Flights)
		player:SetAttribute("LogAnimals", logbook.Animals)
		player:SetAttribute("LogSaved", logbookSaved)
		player:SetAttribute("LogNews", freshCount)
		player:SetAttribute("Plane", plane.Key)
		player:SetAttribute("Planes", table.concat(logbook.Planes, ","))
		player:SetAttribute("Sick", mission.sickCount)
		player:SetAttribute("Handling", mission.handling)
		player:SetAttribute("Waiting", #mission.waiting)
		local calm = {}
		for _, animal in mission.animals do
			table.insert(calm, string.format("%s:%s:%.2f", animal.Name, mission.request.Moods[animal.Name], mission.calm[animal.Name]))
		end
		player:SetAttribute("Calm", table.concat(calm, ";"))
	end
end)

openBoard()
