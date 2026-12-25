-- Views: the title screen, the hangar's camera, the view from the pilot's seat, and
-- the close look at animals waiting to load. Each changes the camera the chase view
-- worked out, through views.apply.
-- In Studio this lives at ReplicatedStorage.RescueFlight.Client.Views.

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)
local FlightModel = require(script.Parent.Parent.FlightModel)
local new, THEME = Ui.new, Ui.THEME

local Views = {}

-- views is the table the main script shares with this one. ctx holds what never
-- changes; live holds what does.
function Views.install(views, ctx, live)
	local Config, context, gui, fullGui, player, state, actAction = ctx.Config, ctx.context, ctx.gui, ctx.fullGui, ctx.player, ctx.state, ctx.actAction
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
	Ui.styleButton(fly)
	views.splash = true
	local splashStart, splashEnd = os.clock(), nil
	views.dismiss = function()
		if not views.splash then
			return
		end
		views.splash = false
		splashEnd = os.clock()
		ctx.sounds.play("Click", 0.45)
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

	-- Cockpit: a button swaps the chase camera for the pilot's seat (the left one) while
	-- in the air. The airframe is hidden from inside and a cabin is drawn round the
	-- camera in its place: the panel with its working instruments, the yokes, throttle
	-- and mixture, the glareshield and cowl, the windscreen pillars, the wing outside,
	-- and behind the seats the crates with the animals in them. A second button looks
	-- back at them.
	local viewButton = ctx.button("ViewButton", "Cockpit", UDim2.new(0.5, 206, 0, 67), UDim2.fromOffset(96, 30), Color3.fromRGB(60, 96, 150))
	viewButton.TextSize = 13
	viewButton:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 8)
	viewButton.Visible = false
	viewAction:WaitForChild("TouchBinding").UIButton = viewButton
	local lookButton = ctx.button("LookButton", "Look back", UDim2.new(0.5, 206, 0, 101), UDim2.fromOffset(96, 30), Color3.fromRGB(60, 96, 150))
	lookButton.TextSize = 13
	lookButton:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 8)
	lookButton.Visible = false
	views.back, views.turn = false, 0
	local function toggleView()
		if views.splash or live.mission.phase == "board" or live.mission.done then
			return
		end
		views.inside = not views.inside
		views.back = false
		ctx.sounds.play("Click", 0.35)
	end
	viewAction.Pressed:Connect(toggleView)
	local function toggleLook()
		if views.inside and views.weight > 0.5 then
			views.back = not views.back
			ctx.sounds.play("Click", 0.35)
		end
	end
	local lookAction = context:FindFirstChild("Look")
	if lookAction then
		lookAction:WaitForChild("TouchBinding").UIButton = lookButton
		lookAction.Pressed:Connect(toggleLook)
	else
		lookButton.Activated:Connect(toggleLook)
	end
	-- Test hooks: DebugView puts the pilot inside (true) or outside (false); DebugLook
	-- turns them to look back (true) or ahead (false).
	player:GetAttributeChangedSignal("DebugView"):Connect(function()
		views.inside = player:GetAttribute("DebugView") == true
		views.back = false
	end)
	player:GetAttributeChangedSignal("DebugLook"):Connect(function()
		views.back = player:GetAttribute("DebugLook") == true
	end)

	-- The cabin, at the planes' model size (the nose along -Z) and drawn at their scale.
	-- It is the same for every plane: from inside, what differs is how many crates.
	local SCALE = Config.PlaneScale
	local cabin = Instance.new("Folder")
	cabin.Name = "Cabin"
	local cabinParts = {}
	local function piece(name, size, offset, color, into, transparency)
		local part = new("Part", {
			Name = name,
			Size = size * SCALE,
			Color = color,
			Material = Enum.Material.SmoothPlastic,
			Transparency = transparency or 0,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			TopSurface = Enum.SurfaceType.Smooth,
			BottomSurface = Enum.SurfaceType.Smooth,
		}, cabin)
		local entry = { part = part, offset = CFrame.new(offset.Position * SCALE) * offset.Rotation }
		table.insert(into or cabinParts, entry)
		return part, entry
	end
	-- The pilot sits on the left, as in any light aeroplane.
	local EYE = Vector3.new(-1.1, 1.9, -2.6)
	local wings = { high = {}, low = {}, twin = {} }
	do
		local at, v3, rgb = CFrame.new, Vector3.new, Color3.fromRGB
		local trim, lining, seat, dark, paint = rgb(176, 170, 156), rgb(160, 154, 140), rgb(70, 84, 110), rgb(24, 26, 30), rgb(228, 230, 234)
		piece("Floor", v3(4.4, 0.2, 10.6), at(0, -0.9, 0.1), rgb(58, 62, 70))
		-- The glareshield overhangs the panel; past it is the top of the engine cowl.
		piece("Glareshield", v3(4.6, 0.12, 1.0), at(0, 1.11, -5.27), dark)
		piece("Cowl", v3(3.3, 0.5, 3.2), at(0, 0.72, -7.2), paint)
		piece("CowlNose", v3(2.5, 0.46, 1.6), at(0, 0.7, -9.6), paint)
		piece("CowlStripe", v3(1.2, 0.03, 4.4), at(0, 0.975, -8.2), rgb(52, 56, 64))
		piece("Roof", v3(4.6, 0.16, 9.6), at(0, 3.0, 0.8), trim)
		piece("WindscreenHeader", v3(4.6, 0.5, 0.2), at(0, 2.72, -3.85), trim)
		piece("Bulkhead", v3(4.4, 3.9, 0.2), at(0, 1.0, 5.4), lining)
		for _, side in { -1, 1 } do
			piece("Pillar", v3(0.16, 2.5, 0.16), at(side * 2.2, 2.0, -4.75) * CFrame.Angles(math.rad(43), 0, 0), trim)
			piece("Wall", v3(0.16, 1.9, 10.6), at(side * 2.2, 0.02, 0.1), trim)
			piece("Sill", v3(0.22, 0.08, 6.6), at(side * 2.12, 1.0, -1.9), lining)
			for _, z in { -1.4, 1.6, 4.4 } do
				piece("WindowPost", v3(0.16, 2.0, 0.28), at(side * 2.2, 1.95, z), trim)
			end
			piece("SeatBack", v3(1.4, 2.2, 0.3), at(side * 1.2, 0.35, -1.7), seat)
			piece("Headrest", v3(0.8, 0.5, 0.25), at(side * 1.2, 1.7, -1.7), seat)
			piece("SeatBase", v3(1.4, 0.3, 1.4), at(side * 1.2, -0.6, -2.4), seat)
			-- What is seen out of the side windows: a high wing and its strut, or a low wing.
			table.insert(wings.high, (piece("Wing", v3(9, 0.3, 3.4), at(side * 6.7, 3.12, -1.6), paint)))
			table.insert(wings.high, (piece("Strut", v3(5.5, 0.12, 0.3), at(side * 4.4, 1.2, -1.6) * CFrame.Angles(0, 0, side * math.rad(40.2)), paint)))
			table.insert(wings.low, (piece("Wing", v3(9, 0.3, 3.6), at(side * 6.7, -0.3, -0.6), paint)))
			-- The twin's engines are out on its wings.
			table.insert(wings.twin, (piece("Nacelle", v3(2.6, 2.2, 7.6), at(side * 8.74, 0.2, -3.2), paint)))
			table.insert(wings.twin, (piece("NacelleBowl", v3(2.4, 2.0, 0.6), at(side * 8.74, 0.2, -7.3), rgb(40, 60, 100))))
		end
		-- Mixture: the red knob, left pushed in. The twin has one for each engine.
		for index, x in { 0.42, 0.54 } do
			local rod = piece("MixtureRod", v3(0.05, 0.05, 0.3), at(x, 0.1, -4.72), rgb(190, 190, 196))
			local knob = piece("MixtureKnob", v3(0.16, 0.16, 0.16), at(x, 0.1, -4.54), rgb(190, 40, 36))
			knob.Shape = Enum.PartType.Ball
			if index == 2 then
				table.insert(wings.twin, rod)
				table.insert(wings.twin, knob)
			end
		end
		-- The flap lever, in its slot to the right of the engine controls.
		piece("FlapSlot", v3(0.07, 0.4, 0.04), at(0.8, -0.02, -4.84), dark)
	end
	local dashPart = piece("Panel", Vector3.new(4.4, 1.56, 0.3), CFrame.new(0, 0.27, -5.0), Color3.fromRGB(84, 88, 96))
	local compassPart = piece("Compass", Vector3.new(0.42, 0.24, 0.3), CFrame.new(0, 1.29, -5.3), Color3.fromRGB(24, 26, 30))
	-- A yoke for each seat: both turn and slide with what the plane is doing.
	local yokes = {}
	for _, side in { -1, 1 } do
		local grey, parts = Color3.fromRGB(36, 38, 42), {}
		-- Only the tops of the grips rise into view; the shaft runs out of sight below.
		piece("YokeColumn", Vector3.new(0.09, 0.09, 0.3), CFrame.new(0, 0, -0.15), grey, parts)
		piece("YokeHub", Vector3.new(0.24, 0.14, 0.09), CFrame.new(0, 0, 0), grey, parts)
		piece("YokeBar", Vector3.new(1.0, 0.08, 0.08), CFrame.new(0, 0, 0.02), grey, parts)
		for _, hand in { -1, 1 } do
			piece("YokeGrip", Vector3.new(0.1, 0.56, 0.1), CFrame.new(hand * 0.52, 0.26, 0.02) * CFrame.Angles(0, 0, hand * math.rad(-8)), grey, parts)
		end
		table.insert(yokes, { x = side * 1.1, parts = parts })
	end
	-- The throttle: pushed in to boost. The twin has one for each engine.
	local throttles, throttleIn = {}, 0.45
	for index, x in { 0.12, 0.24 } do
		local parts = {}
		local rod = piece("ThrottleRod", Vector3.new(0.05, 0.05, 0.56), CFrame.new(0, 0, -0.28), Color3.fromRGB(190, 190, 196), parts)
		local knob = piece("ThrottleKnob", Vector3.new(0.17, 0.17, 0.17), CFrame.new(0, 0, 0.06), Color3.fromRGB(18, 18, 20), parts)
		knob.Shape = Enum.PartType.Ball
		if index == 2 then
			table.insert(wings.twin, rod)
			table.insert(wings.twin, knob)
		end
		table.insert(throttles, { x = x, parts = parts })
	end
	-- The flap lever's handle: up in the cruise, a notch for take-off, down to land.
	local flap, flapDown = {}, 0
	piece("FlapHandle", Vector3.new(0.16, 0.06, 0.14), CFrame.new(0, 0, 0), Color3.fromRGB(226, 228, 232), flap)

	-- The instruments are drawn on the panel's face, PER pixels to a model unit: the
	-- six flight instruments in front of the pilot, the radios in the middle, and the
	-- engine's dials on the right.
	local PER = 250
	local rgb = Color3.fromRGB
	local WHITE, ORANGE = rgb(236, 238, 240), rgb(245, 150, 50)
	local dashGui = new("SurfaceGui", {
		Name = "CockpitPanel",
		Adornee = dashPart,
		Face = Enum.NormalId.Back,
		CanvasSize = Vector2.new(4.4 * PER, 1.56 * PER),
		LightInfluence = 0,
		ResetOnSpawn = false,
		Enabled = false,
	}, player:WaitForChild("PlayerGui"))
	local dash = new("Frame", {
		Name = "Dash",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = rgb(84, 88, 96),
		BorderSizePixel = 0,
	}, dashGui)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), rgb(170, 170, 178)) }, dash)
	local function onPanel(x, y)
		return UDim2.fromOffset((x + 2.2) * PER, (1.05 - y) * PER)
	end
	local function polar(angle, radius)
		return UDim2.fromScale(0.5 + radius * math.sin(math.rad(angle)), 0.5 - radius * math.cos(math.rad(angle)))
	end
	local function gauge(name, x, y, diameter, class)
		local face = new(class or "Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = onPanel(x, y),
			Size = UDim2.fromOffset(diameter * PER, diameter * PER),
			BackgroundColor3 = rgb(12, 13, 16),
			BorderSizePixel = 0,
		}, dash)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, face)
		new("UIStroke", { Color = rgb(30, 32, 36), Thickness = 5 }, face)
		-- A screw in each corner of the mount.
		for _, corner in { { 0.03, 0.03 }, { 0.97, 0.03 }, { 0.03, 0.97 }, { 0.97, 0.97 } } do
			local screw = new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(corner[1], corner[2]),
				Size = UDim2.fromOffset(7, 7),
				BackgroundColor3 = rgb(150, 154, 162),
				BorderSizePixel = 0,
			}, face)
			new("UICorner", { CornerRadius = UDim.new(1, 0) }, screw)
			new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -2, 0, 1), Rotation = 35, BackgroundColor3 = rgb(50, 52, 58), BorderSizePixel = 0 }, screw)
		end
		return face
	end
	local function tick(face, angle, radius, length, thick, color)
		return new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = polar(angle, radius),
			Size = UDim2.fromScale(thick, length),
			Rotation = angle,
			BackgroundColor3 = color or WHITE,
			BorderSizePixel = 0,
		}, face)
	end
	local function arc(face, from, to, radius, thick, color)
		for angle = from, to, 4 do
			tick(face, angle, radius, thick, radius * math.rad(4) * 1.2, color)
		end
	end
	local function words(face, text, position, size, color, rotation)
		return new("TextLabel", {
			Text = text,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position,
			Size = UDim2.fromOffset(120, size + 4),
			Rotation = rotation or 0,
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextSize = size,
			TextColor3 = color or WHITE,
		}, face)
	end
	local function needle(face, length, thick, color, tail)
		local holder = new("Frame", { Name = "Needle", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, face)
		new("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.5 + (tail or 0.08)),
			Size = UDim2.fromScale(thick, length + (tail or 0.08)),
			BackgroundColor3 = color or WHITE,
			BorderSizePixel = 0,
		}, holder)
		return holder
	end
	local function cap(face, size, color)
		local dot = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(size, size),
			BackgroundColor3 = color or rgb(40, 42, 46),
			BorderSizePixel = 0,
		}, face)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
	end
	local panel = {}
	local LEFT, MID, RIGHT, TOP, LOW, DIAL = EYE.X - 0.63, EYE.X, EYE.X + 0.63, 0.68, 0.07, 0.58

	-- Airspeed: white, green and yellow arcs and a red line, as on the real thing.
	local function speedAngle(speed)
		return 30 + (math.clamp(speed, 20, 160) - 20) / 140 * 300
	end
	do
		local face = gauge("Airspeed", LEFT, TOP, DIAL)
		arc(face, speedAngle(35), speedAngle(70), 0.4, 0.035, WHITE)
		arc(face, speedAngle(45), speedAngle(105), 0.455, 0.045, rgb(60, 190, 90))
		arc(face, speedAngle(105), speedAngle(150), 0.455, 0.045, rgb(240, 200, 60))
		tick(face, speedAngle(150), 0.44, 0.1, 0.03, rgb(230, 60, 50))
		for speed = 20, 160, 10 do
			tick(face, speedAngle(speed), 0.44, if speed % 20 == 0 then 0.09 else 0.05, 0.014)
		end
		for speed = 40, 160, 20 do
			words(face, tostring(speed), polar(speedAngle(speed), 0.3), 13)
		end
		words(face, "AIRSPEED", UDim2.fromScale(0.5, 0.36), 9, rgb(170, 176, 186))
		panel.speed = needle(face, 0.4, 0.03)
		cap(face, 0.1)
	end

	-- Attitude: sky over ground behind a fixed pair of wings. The horizon is a gradient
	-- with a hard edge, turned for bank and slid for pitch, so it stays inside the face.
	do
		local face = gauge("Attitude", MID, TOP, DIAL)
		face.BackgroundColor3 = Color3.new(1, 1, 1)
		local sky, ground = rgb(64, 150, 226), rgb(124, 82, 46)
		panel.horizon = new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, sky),
				ColorSequenceKeypoint.new(0.492, sky),
				ColorSequenceKeypoint.new(0.493, WHITE),
				ColorSequenceKeypoint.new(0.507, WHITE),
				ColorSequenceKeypoint.new(0.508, ground),
				ColorSequenceKeypoint.new(1, ground),
			}),
		}, face)
		panel.roll = new("Frame", { Name = "Roll", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, face)
		panel.ladder = new("Frame", { Name = "Ladder", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, panel.roll)
		for _, pitch in { -10, 10 } do
			new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5 - pitch * 0.012),
				Size = UDim2.fromScale(0.2, 0.012),
				BackgroundColor3 = WHITE,
				BorderSizePixel = 0,
			}, panel.ladder)
		end
		for _, bank in { -60, -30, -20, -10, 0, 10, 20, 30, 60 } do
			tick(panel.roll, bank, 0.45, if bank % 30 == 0 then 0.09 else 0.05, 0.016)
		end
		tick(face, 0, 0.36, 0.07, 0.04, ORANGE) -- the bank pointer
		for _, side in { -1, 1 } do
			new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5 + side * 0.2, 0.5),
				Size = UDim2.fromScale(0.2, 0.035),
				BackgroundColor3 = ORANGE,
				BorderSizePixel = 0,
			}, face)
		end
		cap(face, 0.06, ORANGE)
	end

	-- Altimeter: the long hand goes round once in a hundred, the short one in a thousand.
	do
		local face = gauge("Altimeter", RIGHT, TOP, DIAL)
		for step = 0, 49 do
			tick(face, step * 7.2, 0.44, if step % 5 == 0 then 0.09 else 0.045, 0.014)
		end
		for digit = 0, 9 do
			words(face, tostring(digit), polar(digit * 36, 0.31), 14)
		end
		words(face, "ALT", UDim2.fromScale(0.5, 0.36), 9, rgb(170, 176, 186))
		-- The pressure setting, in its little window.
		local window = new("TextLabel", {
			Text = "29.92",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.7, 0.5),
			Size = UDim2.fromOffset(30, 12),
			BackgroundColor3 = rgb(226, 226, 214),
			BorderSizePixel = 0,
			Font = Enum.Font.Code,
			TextSize = 9,
			TextColor3 = rgb(16, 16, 18),
		}, face)
		new("UICorner", { CornerRadius = UDim.new(0, 2) }, window)
		panel.altShort = needle(face, 0.24, 0.05)
		panel.altLong = needle(face, 0.4, 0.028)
		cap(face, 0.1)
	end

	-- Turn coordinator: a little aeroplane that banks with the turn, over the ball.
	do
		local face = gauge("TurnCoordinator", LEFT, LOW, DIAL)
		for _, angle in { -110, -90, 90, 110 } do
			tick(face, angle, 0.43, 0.09, 0.022)
		end
		words(face, "L", polar(-118, 0.33), 12)
		words(face, "R", polar(118, 0.33), 12)
		words(face, "TURN COORDINATOR", UDim2.fromScale(0.5, 0.2), 7, rgb(170, 176, 186))
		words(face, "2 MIN", UDim2.fromScale(0.5, 0.9), 7, rgb(170, 176, 186))
		local tube = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.76),
			Size = UDim2.fromScale(0.5, 0.11),
			BackgroundColor3 = rgb(200, 204, 196),
			BorderSizePixel = 0,
		}, face)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, tube)
		local ball = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.24, 1),
			BackgroundColor3 = rgb(16, 16, 18),
			BorderSizePixel = 0,
		}, tube)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, ball)
		panel.turn = new("Frame", { Name = "Plane", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, face)
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.72, 0.03), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, panel.turn)
		new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.03, 0.1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, panel.turn)
		cap(panel.turn, 0.1, WHITE)
	end

	-- Heading indicator: the compass card turns under a fixed aeroplane.
	do
		local face = gauge("Heading", MID, LOW, DIAL)
		panel.card = new("Frame", { Name = "Card", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, face)
		local marks = { [0] = "N", [90] = "E", [180] = "S", [270] = "W" }
		for angle = 0, 350, 10 do
			tick(panel.card, angle, 0.45, if angle % 30 == 0 then 0.09 else 0.05, 0.014)
			if angle % 30 == 0 then
				words(panel.card, marks[angle] or tostring(angle // 10), polar(angle, 0.32), 13, nil, angle)
			end
		end
		tick(face, 0, 0.44, 0.1, 0.03, ORANGE) -- the lubber line
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.03, 0.3), BackgroundColor3 = ORANGE, BorderSizePixel = 0 }, face)
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.47), Size = UDim2.fromScale(0.26, 0.03), BackgroundColor3 = ORANGE, BorderSizePixel = 0 }, face)
		new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.62), Size = UDim2.fromScale(0.1, 0.025), BackgroundColor3 = ORANGE, BorderSizePixel = 0 }, face)
	end

	-- Vertical speed: level is at nine o'clock, climbing goes up and round.
	do
		local face = gauge("VerticalSpeed", RIGHT, LOW, DIAL)
		for step = -15, 15 do
			tick(face, 270 + step * 10, 0.44, if step % 5 == 0 then 0.09 else 0.045, 0.014)
		end
		for _, mark in { { 0, "0" }, { 50, "10" }, { 100, "20" }, { 150, "30" }, { -50, "10" }, { -100, "20" }, { -150, "30" } } do
			words(face, mark[2], polar(270 + mark[1], 0.31), 12)
		end
		words(face, "UP", UDim2.fromScale(0.36, 0.38), 8, rgb(170, 176, 186))
		words(face, "DN", UDim2.fromScale(0.36, 0.62), 8, rgb(170, 176, 186))
		words(face, "VERTICAL SPEED", UDim2.fromScale(0.62, 0.5), 6, rgb(170, 176, 186))
		panel.vsi = needle(face, 0.4, 0.03)
		cap(face, 0.1)
	end

	-- The middle of the panel: warning lamps, a GPS that knows where the flight is
	-- going, and a radio.
	local function box(name, x, y, width, height, color)
		local frame = new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0, 0),
			Position = onPanel(x, y),
			Size = UDim2.fromOffset(width * PER, height * PER),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
		}, dash)
		new("UICorner", { CornerRadius = UDim.new(0, 5) }, frame)
		return frame
	end
	local function line(parent, y, height, size, color, text, align)
		return new("TextLabel", {
			Text = text or "",
			Position = UDim2.new(0, 8, y, 0),
			Size = UDim2.new(1, -16, height, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.Code,
			TextSize = size,
			TextColor3 = color,
			TextXAlignment = align or Enum.TextXAlignment.Left,
		}, parent)
	end
	local STACK, STACK_WIDE = -0.12, 0.86
	panel.lamps = {}
	for index, lamp in { { "LOW FUEL", rgb(235, 60, 50) }, { "ICE", rgb(110, 200, 255) }, { "STORM", rgb(245, 180, 50) } } do
		local frame = box(lamp[1], STACK + (index - 1) * (STACK_WIDE / 3) + 0.01, 0.96, STACK_WIDE / 3 - 0.02, 0.1, rgb(26, 28, 32))
		local label = new("TextLabel", { Text = lamp[1], Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = rgb(70, 72, 78) }, frame)
		panel.lamps[index] = { frame = frame, label = label, color = lamp[2], lit = false }
	end
	local gps = box("Gps", STACK, 0.83, STACK_WIDE, 0.43, rgb(20, 22, 26))
	local screen = new("Frame", { Position = UDim2.new(0, 6, 0, 6), Size = UDim2.new(1, -12, 1, -12), BackgroundColor3 = rgb(8, 22, 30), BorderSizePixel = 0 }, gps)
	panel.gpsName = line(screen, 0.04, 0.3, 17, rgb(120, 240, 170))
	panel.gpsLine = line(screen, 0.36, 0.28, 14, rgb(120, 220, 255))
	panel.gpsTime = line(screen, 0.66, 0.28, 14, rgb(120, 220, 255))
	local radio = box("Radio", STACK, 0.37, STACK_WIDE, 0.15, rgb(20, 22, 26))
	line(radio, 0, 1, 14, rgb(255, 150, 60), "COM 122.80")
	line(radio, 0, 1, 14, rgb(255, 150, 60), "NAV 113.90", Enum.TextXAlignment.Right)
	words(dash, "THROTTLE", onPanel(0.12, -0.03), 7, rgb(210, 214, 220))
	words(dash, "MIXTURE", onPanel(0.42, -0.03), 7, rgb(210, 214, 220))

	-- The engine's side: fuel and revs nearest the pilot (clear of the touch buttons),
	-- then oil, and a clock that times the flight.
	local function rpmAngle(revs)
		return -135 + math.clamp(revs, 0, 35) / 35 * 270
	end
	do
		local face = gauge("Tachometer", 1.14, LOW, 0.52)
		arc(face, rpmAngle(21), rpmAngle(25), 0.45, 0.045, rgb(60, 190, 90))
		tick(face, rpmAngle(27), 0.44, 0.1, 0.03, rgb(230, 60, 50))
		for revs = 0, 35 do
			if revs % 5 == 0 then
				tick(face, rpmAngle(revs), 0.44, 0.09, 0.016)
				words(face, tostring(revs), polar(rpmAngle(revs), 0.3), 11)
			end
		end
		words(face, "RPM", UDim2.fromScale(0.5, 0.66), 9, rgb(170, 176, 186))
		words(face, "x100", UDim2.fromScale(0.5, 0.76), 7, rgb(170, 176, 186))
		panel.tach = needle(face, 0.4, 0.03)
		-- The twin's second engine has a needle of its own.
		panel.tachRight = needle(face, 0.4, 0.03, ORANGE)
		panel.tachRight.Visible = false
		cap(face, 0.1)
	end
	do
		local face = gauge("Fuel", 1.14, TOP, 0.52)
		arc(face, -60, -36, 0.45, 0.045, rgb(230, 60, 50))
		for _, mark in { { -60, "E" }, { 0, "1/2" }, { 60, "F" } } do
			tick(face, mark[1], 0.44, 0.09, 0.016)
			words(face, mark[2], polar(mark[1], 0.29), 11)
		end
		tick(face, -30, 0.44, 0.05, 0.014)
		tick(face, 30, 0.44, 0.05, 0.014)
		words(face, "FUEL", UDim2.fromScale(0.5, 0.7), 9, rgb(170, 176, 186))
		panel.fuel = needle(face, 0.4, 0.03)
		cap(face, 0.1)
	end
	do
		local face = gauge("Oil", 1.84, TOP, 0.52)
		for _, half in { { -1, "TEMP" }, { 1, "PRESS" } } do
			local side = half[1]
			arc(face, side * 60, side * 110, 0.45, 0.045, rgb(60, 190, 90))
			tick(face, side * 40, 0.44, 0.09, 0.016)
			tick(face, side * 140, 0.44, 0.09, 0.03, rgb(230, 60, 50))
			words(face, half[2], UDim2.fromScale(0.5 + side * 0.2, 0.84), 7, rgb(170, 176, 186))
			needle(face, 0.36, 0.025, WHITE, 0).Rotation = side * 84
		end
		words(face, "OIL", UDim2.fromScale(0.5, 0.2), 9, rgb(170, 176, 186))
		cap(face, 0.08)
	end
	local clock = box("Clock", 1.6, 0.21, 0.48, 0.28, rgb(20, 22, 26))
	line(clock, 0.04, 0.3, 9, rgb(170, 176, 186), "FLIGHT TIME", Enum.TextXAlignment.Center)
	panel.clock = line(clock, 0.34, 0.6, 22, rgb(255, 150, 60), "0:00", Enum.TextXAlignment.Center)

	-- Along the bottom: the magneto key and the switches under the flight instruments,
	-- the flap marks beside the lever, and the circuit breakers on the right.
	do
		local grey = rgb(210, 214, 220)
		local key = gauge("Magnetos", -1.88, -0.36, 0.2)
		for index, mark in { "OFF", "R", "L", "BOTH" } do
			local angle = -75 + (index - 1) * 50
			tick(key, angle, 0.44, 0.1, 0.04)
			words(dash, mark, onPanel(-1.88 + 0.155 * math.sin(math.rad(angle)), -0.36 + 0.155 * math.cos(math.rad(angle))), 6, grey)
		end
		local slot = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.16, 0.62), Rotation = 75, BackgroundColor3 = rgb(196, 170, 96), BorderSizePixel = 0 }, key)
		new("UICorner", { CornerRadius = UDim.new(0, 2) }, slot)
		panel.switches = {}
		for index, switch in { { "MASTER", rgb(214, 60, 52) }, { "ALT", rgb(214, 60, 52) }, { "PUMP", WHITE }, { "BCN", WHITE }, { "LAND", WHITE }, { "NAV", WHITE }, { "STRB", WHITE }, { "PITOT", WHITE } } do
			local x = -1.6 + (index - 1) * 0.165
			words(dash, switch[1], onPanel(x, -0.25), 6, grey)
			local rocker = new("Frame", {
				Name = switch[1],
				AnchorPoint = Vector2.new(0.5, 0),
				Position = onPanel(x, -0.29),
				Size = UDim2.fromOffset(0.09 * PER, 0.17 * PER),
				BackgroundColor3 = switch[2],
				BorderSizePixel = 0,
			}, dash)
			new("UICorner", { CornerRadius = UDim.new(0, 3) }, rocker)
			new("UIStroke", { Color = rgb(24, 26, 30), Thickness = 2 }, rocker)
			-- A rocker that is on is pressed in at the top: the top half catches less light.
			local shade = new("UIGradient", { Rotation = 90, Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(120, 120, 124)),
				ColorSequenceKeypoint.new(0.5, rgb(150, 150, 154)),
				ColorSequenceKeypoint.new(0.51, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(1, rgb(215, 215, 218)),
			}) }, rocker)
			panel.switches[switch[1]] = { shade = shade, on = true }
		end
		words(dash, "FLAPS", onPanel(0.76, 0.24), 7, grey)
		for _, mark in { { 0.15, "UP" }, { 0.03, "10" }, { -0.09, "20" }, { -0.21, "FULL" } } do
			words(dash, mark[2], onPanel(0.68, mark[1]), 6, grey)
		end
		for index = 1, 12 do
			local breaker = new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = onPanel(0.74 + index * 0.115, -0.38),
				Size = UDim2.fromOffset(15, 15),
				BackgroundColor3 = rgb(20, 20, 22),
				BorderSizePixel = 0,
			}, dash)
			new("UICorner", { CornerRadius = UDim.new(1, 0) }, breaker)
			new("UIStroke", { Color = rgb(150, 154, 162), Thickness = 2 }, breaker)
		end
		words(dash, "CIRCUIT BREAKERS", onPanel(1.5, -0.28), 6, grey)
		panel.placard = words(dash, "", onPanel(1.53, 1.0), 9, grey)
		panel.placard.Size = UDim2.fromOffset(260, 13)
	end
	-- A rocker switch thrown on or off.
	local function setSwitch(name, on)
		local switch = panel.switches[name]
		if switch.on ~= on then
			switch.on = on
			switch.shade.Rotation = if on then 90 else -90
		end
	end

	-- The compass on the glareshield.
	local compassGui = new("SurfaceGui", {
		Name = "CockpitCompass",
		Adornee = compassPart,
		Face = Enum.NormalId.Back,
		CanvasSize = Vector2.new(138, 78),
		LightInfluence = 0,
		ResetOnSpawn = false,
		Enabled = false,
	}, player.PlayerGui)
	local compassText = new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = rgb(10, 12, 14),
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 34,
		TextColor3 = WHITE,
		Text = "N",
	}, compassGui)
	new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(0, 2, 1, 0), BackgroundColor3 = ORANGE, BackgroundTransparency = 0.4, BorderSizePixel = 0 }, compassText)

	-- Sets every instrument from the plane's state.
	local POINTS = { [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }
	local revs, gpsAt = 0, 0
	local function showPanel(planeCFrame, dt)
		local heading = (math.deg(-state.yaw) % 360 + 360) % 360
		local height = math.max(0, state.pos.Y)
		panel.speed.Rotation = speedAngle(state.speed)
		-- In a right bank the horizon tips the other way; nose up, it sinks.
		local roll = math.deg(math.asin(math.clamp(planeCFrame.RightVector.Y, -1, 1)))
		local sink = math.clamp(math.deg(math.asin(math.clamp(planeCFrame.LookVector.Y, -1, 1))), -16, 16) * 0.012
		panel.roll.Rotation = roll
		panel.ladder.Position = UDim2.fromScale(0.5, 0.5 + sink)
		panel.horizon.Rotation = 90 + roll
		panel.horizon.Offset = Vector2.new(-math.sin(math.rad(roll)), math.cos(math.rad(roll))) * sink
		panel.altLong.Rotation = height % 100 * 3.6
		panel.altShort.Rotation = height * 0.36
		panel.turn.Rotation = state.turn * 22
		panel.card.Rotation = -heading
		panel.vsi.Rotation = 270 + math.clamp(state.climb / Config.ClimbRate, -1, 1) * 150
		revs += ((if state.fuel <= 0 then 6 elseif state.boosting then 26.5 else 23.5) - revs) * math.min(1, 3 * dt)
		panel.tach.Rotation = rpmAngle(revs)
		panel.tachRight.Rotation = rpmAngle(revs * 0.985)
		-- Pitot heat goes on with the first ice; the landing light for take-off and landing.
		setSwitch("PITOT", (state.ice or 0) > 0.01 or state.pos.Y > Config.Icing.Level)
		setSwitch("LAND", state.mode == "takeoff" or state.mode == "landing")
		setSwitch("PUMP", state.mode == "takeoff" or state.mode == "landing")
		local fuel = math.clamp(state.fuel / Config.FuelCapacity, 0, 1)
		panel.fuel.Rotation = -60 + 120 * fuel
		for index, lit in { fuel < 0.2, (state.ice or 0) > 0.01, state.inStorm == true } do
			local lamp = panel.lamps[index]
			if lamp.lit ~= lit then
				lamp.lit = lit
				lamp.frame.BackgroundColor3 = if lit then lamp.color else rgb(26, 28, 32)
				lamp.label.TextColor3 = if lit then rgb(20, 20, 22) else rgb(70, 72, 78)
			end
		end
		local now = os.clock()
		if now - gpsAt > 0.25 then
			gpsAt = now
			local target = ctx.target and ctx.target()
			if target then
				local to = target.Center - state.pos
				local distance = FlightModel.flatDistance(target.Center, state.pos)
				local bearing = (math.deg(math.atan2(to.X, -to.Z)) % 360 + 360) % 360
				local seconds = distance / math.max(20, state.speed)
				panel.gpsName.Text = target.Town:upper()
				panel.gpsLine.Text = string.format("BRG %03d  DIS %d", math.round(bearing) % 360, distance)
				panel.gpsTime.Text = string.format("ETE %d:%02d", seconds // 60, seconds % 60)
			else
				panel.gpsName.Text = "NO FLIGHT PLAN"
				panel.gpsLine.Text = ""
				panel.gpsTime.Text = ""
			end
			local elapsed = live.mission.elapsed or 0
			panel.clock.Text = string.format("%d:%02d", elapsed // 60, elapsed % 60)
			local nearest = math.round(heading / 45) * 45 % 360
			compassText.Text = if math.abs((heading - nearest + 180) % 360 - 180) < 8 then POINTS[nearest] else string.format("%02d", math.round(heading / 10) % 36)
		end
	end

	-- The crates behind the seats, one for each animal aboard, each with its animal in
	-- it, and a tag on the crate with the animal's name and how it is doing.
	local crates = { parts = {}, animals = {}, key = "" }
	local animalModels = ctx.shared:FindFirstChild("AnimalModels")
	local function clearCrates()
		for _, entry in crates.parts do
			entry.part:Destroy()
		end
		for _, entry in crates.animals do
			entry.model:Destroy()
			entry.board:Destroy()
			entry.tag:Destroy()
		end
		crates.parts, crates.animals = {}, {}
	end
	local function buildCrates()
		clearCrates()
		local wire, base = Color3.fromRGB(150, 156, 168), Color3.fromRGB(64, 70, 82)
		for index, animal in live.mission.aboard do
			local column, row = (index - 1) % 2, math.floor((index - 1) / 2)
			local x, z = (column * 2 - 1) * 1.02, 0.6 + row * 1.72
			piece("CrateBase", Vector3.new(1.7, 0.12, 1.55), CFrame.new(x, -0.74, z), base, crates.parts)
			piece("CrateTop", Vector3.new(1.7, 0.06, 1.55), CFrame.new(x, 0.72, z), Color3.fromRGB(190, 205, 225), crates.parts, 0.82)
			for _, edge in { -0.775, 0.775 } do
				piece("CrateRim", Vector3.new(1.7, 0.07, 0.07), CFrame.new(x, 0.72, z + edge), wire, crates.parts)
			end
			local shell = piece("CrateShell", Vector3.new(1.66, 1.4, 1.5), CFrame.new(x, 0, z), Color3.fromRGB(190, 205, 225), crates.parts, 0.82)
			for _, bar in { -0.8, -0.4, 0, 0.4, 0.8 } do
				piece("CrateBar", Vector3.new(0.05, 1.4, 0.05), CFrame.new(x + bar, 0, z - 0.775), wire, crates.parts)
			end
			local template = animalModels and animalModels:FindFirstChild(animal.Kind)
			if template and template.PrimaryPart then
				local model = template:Clone()
				model.Name = animal.Name
				local unit = model.PrimaryPart.Size.Y / model:GetScale()
				local tall = 1.2 * (Config.AnimalHeights[animal.Kind] or 4) / 6.2
				model:ScaleTo(tall * SCALE / unit)
				for _, part in model:GetDescendants() do
					if part:IsA("BasePart") then
						part.CastShadow = false
					end
				end
				model.Parent = cabin
				-- The tag stands on the crate's front edge, tipped back to face the pilot.
				local tag = piece("CrateTag", Vector3.new(1.66, 0.34, 0.04), CFrame.new(x, 0.93, z - 0.72) * CFrame.Angles(math.rad(32), 0, 0), Color3.fromRGB(34, 40, 54), crates.parts)
				local board = new("SurfaceGui", {
					Name = "CrateTag",
					Adornee = tag,
					Face = Enum.NormalId.Front,
					CanvasSize = Vector2.new(415, 85),
					LightInfluence = 0,
					ResetOnSpawn = false,
				}, player.PlayerGui)
				local words = new("TextLabel", {
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					Font = Enum.Font.GothamBold,
					TextScaled = true,
					TextColor3 = Color3.fromRGB(255, 235, 190),
					Text = animal.Name,
				}, board)
				new("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, words)
				table.insert(crates.animals, { model = model, board = board, tag = tag, words = words, said = "", animal = animal, feet = Vector3.new(x, -0.68, z) * SCALE, seed = index * 1.7 })
			end
		end
	end

	-- Ice: frost creeps in from the edges of the screen, and a small gauge beside the
	-- fuel bar says how high the plane is and how much ice it carries.
	local frost = {}
	for _, edge in { { 0, 0, 1, 0.3, 90 }, { 0, 0.7, 1, 0.3, -90 }, { 0, 0, 0.22, 1, 0 }, { 0.78, 0, 0.22, 1, 180 } } do
		local frame = new("Frame", {
			Name = "Frost",
			Position = UDim2.fromScale(edge[1], edge[2]),
			Size = UDim2.fromScale(edge[3], edge[4]),
			BackgroundColor3 = Color3.fromRGB(226, 242, 255),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Active = false,
			ZIndex = 0,
		}, fullGui)
		new("UIGradient", { Rotation = edge[5], Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.6, 0.75), NumberSequenceKeypoint.new(1, 1) }) }, frame)
		table.insert(frost, frame)
	end
	local heightText = new("TextLabel", {
		Name = "Height",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(0.5, -158, 0, 54),
		Size = UDim2.fromOffset(110, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.5,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		ZIndex = 4,
	}, gui)
	local iceBack = new("Frame", {
		Name = "Ice",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(0.5, -158, 0, 71),
		Size = UDim2.fromOffset(84, 7),
		BackgroundColor3 = Color3.fromRGB(30, 30, 35),
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 4,
	}, gui)
	local iceFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(170, 220, 255), BorderSizePixel = 0, ZIndex = 4 }, iceBack)
	local function showIce()
		local ice = state.ice or 0
		local level = Config.Icing.Level
		for _, frame in frost do
			frame.BackgroundTransparency = 1 - 0.8 * ice
		end
		local airborne = state.mode ~= "parked"
		heightText.Visible = airborne
		if airborne then
			heightText.Text = string.format("HEIGHT %d", state.pos.Y)
			heightText.TextColor3 = if state.pos.Y > level then Color3.fromRGB(170, 220, 255) else Color3.new(1, 1, 1)
		end
		iceBack.Visible = ice > 0.01
		iceFill.Size = UDim2.fromScale(ice, 1)
		iceFill.BackgroundColor3 = if ice > Config.Icing.HeavyAbove then Color3.fromRGB(255, 120, 110) else Color3.fromRGB(170, 220, 255)
		local shown = math.floor(ice * 20 + 0.5) / 20
		if player:GetAttribute("Ice") ~= shown then
			player:SetAttribute("Ice", shown)
		end
	end

	local hidden = false
	views.apply = function(view, fieldOfView, dt, planeCFrame)
		local now = os.clock()
		local still = GuiService.ReducedMotionEnabled
		showIce()

		-- The pilot's seat, in the air only: on the ground the outside view shows the animals.
		local want = if views.inside and state.mode ~= "parked" and not live.shot then 1 else 0
		views.weight += (want - views.weight) * math.min(1, 6 * dt)
		local weight = views.weight
		if math.abs(weight - want) < 0.01 then
			weight = want
		end
		if want == 0 then
			views.back = false
		end
		-- Looking back: the pilot turns round in the seat, and leans up to see over it.
		views.turn += ((if views.back then 1 else 0) - views.turn) * math.min(1, 5 * dt)
		local turn = if math.abs(views.turn - (if views.back then 1 else 0)) < 0.005 then (if views.back then 1 else 0) else views.turn
		local frame = if still then CFrame.new(planeCFrame.Position) * CFrame.Angles(0, state.yaw, 0) else planeCFrame
		if weight > 0.02 then
			local eye = EYE:Lerp(Vector3.new(0, 2.45, -2.3), turn) * SCALE
			local seat = frame * CFrame.new(eye) * CFrame.Angles(0, math.pi * turn, 0) * CFrame.Angles(math.rad(-8 - 22 * turn), 0, 0)
			view = view:Lerp(seat, weight)
			fieldOfView += (78 - fieldOfView) * weight
			showPanel(planeCFrame, dt)
		end
		local hide = weight > 0.5
		if hide ~= hidden then
			hidden = hide
			for _, entry in live.planeParts do
				-- All but the propeller's blur, which is seen ahead through the windscreen.
				if not entry.disc then
					entry.part.LocalTransparencyModifier = if hide then 1 else 0
				end
			end
			cabin.Parent = if hide then ctx.world else nil
			dashGui.Enabled = hide
			compassGui.Enabled = hide
			-- From the seat the Land button moves up over the cowl, clear of the instruments.
			if ctx.actButton then
				ctx.actButton.Position = if hide then UDim2.new(0.5, 0, 0.53, 0) else UDim2.new(0.5, 0, 1, -70)
				ctx.actButton.Size = if hide then UDim2.fromOffset(210, 46) else UDim2.fromOffset(240, 64)
			end
			-- Messages go up with it, into the windscreen.
			if ctx.messageText then
				ctx.messageText.Position = if hide then UDim2.new(0.5, 0, 0.44, 0) else UDim2.new(0.5, 0, 1, -110)
			end
			-- The Kestrel's wing is overhead; the others' are below the windows.
			local flown = live.logbook.Plane or "four"
			local low, twin = flown ~= "four", flown == "twin"
			for _, part in wings.high do
				part.Transparency = if low then 1 else 0
			end
			for _, part in wings.low do
				part.Transparency = if low then 0 else 1
			end
			for _, part in wings.twin do
				part.Transparency = if twin then 0 else 1
			end
			panel.tachRight.Visible = twin
			for _, plane in Config.Planes do
				if plane.Key == flown then
					panel.placard.Text = plane.Name:upper() .. "  -  DAY VFR"
				end
			end
			if not hide then
				clearCrates()
				crates.key = ""
			end
		end
		if hide then
			-- The cabin goes where the plane goes.
			for _, entry in cabinParts do
				entry.part.CFrame = frame * entry.offset
			end
			-- Pulled back to climb, turned to bank.
			local pull = math.clamp(state.climb / Config.ClimbRate, -1, 1) * 0.2
			for _, yoke in yokes do
				local grip = frame * CFrame.new(Vector3.new(yoke.x, 0.1, -4.0 + pull) * SCALE) * CFrame.Angles(0, 0, -state.turn * math.rad(40))
				for _, entry in yoke.parts do
					entry.part.CFrame = grip * entry.offset
				end
			end
			throttleIn += ((if state.boosting then 1 else 0.45) - throttleIn) * math.min(1, 5 * dt)
			for _, lever in throttles do
				local at = frame * CFrame.new(Vector3.new(lever.x, 0.1, -4.28 - throttleIn * 0.25) * SCALE)
				for _, entry in lever.parts do
					entry.part.CFrame = at * entry.offset
				end
			end
			flapDown += ((if state.mode == "landing" then 1 elseif state.mode == "takeoff" then 0.33 else 0) - flapDown) * math.min(1, 2 * dt)
			for _, entry in flap do
				entry.part.CFrame = frame * CFrame.new(Vector3.new(0.8, 0.15 - flapDown * 0.36, -4.78) * SCALE) * entry.offset
			end
			local names = {}
			for _, animal in live.mission.aboard do
				table.insert(names, animal.Name)
			end
			local key = table.concat(names, ",")
			if key ~= crates.key then
				crates.key = key
				buildCrates()
			end
			for _, entry in crates.parts do
				entry.part.CFrame = frame * entry.offset
			end
			for _, entry in crates.animals do
				-- A frightened animal trembles; a settled one sways with the plane.
				local calm = live.mission.calm[entry.animal.Name] or 1
				local shake = if still then 0 elseif calm < 0.5 then math.sin(now * 38 + entry.seed) * 0.035 else math.sin(now * 1.6 + entry.seed) * 0.02
				entry.model:PivotTo(frame * CFrame.new(entry.feet + Vector3.new(shake * SCALE, 0, 0)) * CFrame.Angles(0, shake * 2, 0))
				local said = string.format("%s: %s", entry.animal.Name, ctx.moodWord(entry.animal))
				if said ~= entry.said then
					entry.said = said
					entry.words.Text = said
				end
			end
		end
		viewButton.Visible = live.mission.phase ~= "board" and not live.mission.done and live.logbook.Flights > 0 -- not on the first flight
		viewButton.Text = if views.inside then "Chase view" else "Cockpit"
		lookButton.Visible = viewButton.Visible and hide
		lookButton.Text = if views.back then "Look ahead" else "Look back"
		local looking = if hide then (if views.back then "back" else "ahead") else ""
		if player:GetAttribute("Cockpit") ~= looking then
			player:SetAttribute("Cockpit", looking)
		end

		-- Title screen, easing back to the chase view once Fly is pressed.
		if views.splash or (splashEnd and now - splashEnd < 1.4) then
			local angle = math.rad(38) + (if still then 0 else (now - splashStart) * 0.05)
			local centre = state.pos + Vector3.new(0, 2, 0)
			local from = centre + Vector3.new(-math.sin(angle) * 62, 11, -math.cos(angle) * 62)
			local held = if views.splash then 1 else 1 - Ui.countEase((now - splashEnd) / 1.4)
			view = view:Lerp(CFrame.lookAt(from, centre), held)
			fieldOfView += (52 - fieldOfView) * held
		end

		-- The hangar: the plane on show turns slowly on its mark.
		if views.hangar and pad and hangarCamera then
			view = hangarCamera.CFrame
			fieldOfView = 55
			local turn = math.rad(205) + (if still then 0 else now * 0.22)
			local base = CFrame.new(pad.Position + Vector3.new(0, pad.Size.Y / 2 + 2.9 * Config.PlaneScale, 0)) * CFrame.Angles(0, turn, 0)
			for _, entry in views.display or {} do
				entry.part.CFrame = base * entry.offset
			end
		end
		return view, fieldOfView
	end

	-- Loading: parked beside animals waiting to come aboard, the camera comes down
	-- between the plane and them, close, to see their faces, and stays while they hop in.
	do
		local weight, mid, spread = 0, nil, 0
		local inner = views.apply
		views.apply = function(view, fieldOfView, dt, planeCFrame)
			local request = live.mission.request
			local waitingHere = request ~= nil
				and not live.mission.done
				and state.mode == "parked"
				and live.mission.phase == "outbound"
				and state.strip == request.Pickup
				and live.animalStrip == state.strip
				and #live.animalEntries > 0
			if waitingHere then
				local centre = Vector3.zero
				for _, entry in live.animalEntries do
					centre += entry.spot / #live.animalEntries
				end
				mid, spread = centre, 0
				for _, entry in live.animalEntries do
					spread = math.max(spread, (entry.spot - centre).Magnitude)
				end
			end
			local want = if mid and not GuiService.ReducedMotionEnabled and (waitingHere or (state.mode == "parked" and os.clock() < live.loadingUntil + 0.5)) then 1 else 0
			weight = math.clamp(weight + (if want == 1 then dt else -dt) / 1.4, 0, 1)
			if weight > 0 and mid then
				local eased = Ui.countEase(weight)
				-- They stand facing the plane, so the camera looks back at them from its side:
				-- far enough to take in the whole row, and never as far back as the wing.
				local toPlane = Vector3.new(state.pos.X - mid.X, 0, state.pos.Z - mid.Z)
				local distance = math.min(math.max(14, spread + 9), toPlane.Magnitude * 0.72)
				local from = mid + toPlane.Unit * distance + Vector3.new(0, 3.5, 0)
				local at = mid + Vector3.new(0, 3, 0) -- between them and their names
				view = view:Lerp(CFrame.lookAt(from, at), eased)
				fieldOfView += (58 - fieldOfView) * eased
			elseif weight == 0 then
				mid = nil
			end
			return inner(view, fieldOfView, dt, planeCFrame)
		end
	end
end

return Views
