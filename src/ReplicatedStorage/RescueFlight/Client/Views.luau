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

	-- Cockpit: a button swaps the chase camera for the pilot's seat while in the air.
	-- The airframe is hidden from inside and a cabin is drawn round the camera in its
	-- place: the panel and its dials, the yoke, the windscreen pillars, and behind the
	-- seats the crates with the animals in them. A second button looks back at them.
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
	do
		local at, v3, rgb = CFrame.new, Vector3.new, Color3.fromRGB
		local trim, lining, seat = rgb(176, 170, 156), rgb(160, 154, 140), rgb(70, 84, 110)
		piece("Floor", v3(4.4, 0.2, 10.6), at(0, -0.9, 0.1), rgb(58, 62, 70))
		piece("Glareshield", v3(4.6, 0.14, 1.2), at(0, 0.64, -5.4), rgb(20, 22, 26))
		piece("Cowl", v3(3.6, 0.5, 4.4), at(0, 0.3, -7.9), rgb(206, 208, 212))
		piece("Roof", v3(4.6, 0.16, 9.6), at(0, 3.0, 0.8), trim)
		piece("WindscreenBow", v3(4.6, 0.18, 0.25), at(0, 2.9, -4.0), trim)
		piece("Bulkhead", v3(4.4, 3.9, 0.2), at(0, 1.0, 5.4), lining)
		for _, side in { -1, 1 } do
			piece("Pillar", v3(0.13, 2.6, 0.13), at(side * 2.2, 1.8, -4.6) * CFrame.Angles(math.rad(-28), 0, 0), trim)
			piece("Wall", v3(0.16, 1.9, 10.6), at(side * 2.2, 0.02, 0.1), trim)
			for _, z in { -1.4, 1.6, 4.4 } do
				piece("WindowPost", v3(0.16, 2.0, 0.28), at(side * 2.2, 1.95, z), trim)
			end
			piece("SeatBack", v3(1.4, 2.2, 0.3), at(side * 1.2, 0.35, -1.7), seat)
			piece("Headrest", v3(0.8, 0.5, 0.25), at(side * 1.2, 1.7, -1.7), seat)
			piece("SeatBase", v3(1.4, 0.3, 1.4), at(side * 1.2, -0.6, -2.4), seat)
		end
	end
	local dashPart = piece("Panel", Vector3.new(4.4, 1.5, 0.3), CFrame.new(0, -0.15, -5.0), Color3.fromRGB(30, 32, 38))
	-- The yoke turns with the plane.
	local yoke = {}
	do
		local grey = Color3.fromRGB(46, 48, 54)
		piece("YokeBar", Vector3.new(0.6, 0.1, 0.1), CFrame.new(0, 0, 0), grey, yoke)
		piece("YokeGrip", Vector3.new(0.1, 0.32, 0.1), CFrame.new(-0.3, 0.12, 0), grey, yoke)
		piece("YokeGrip", Vector3.new(0.1, 0.32, 0.1), CFrame.new(0.3, 0.12, 0), grey, yoke)
		piece("YokeColumn", Vector3.new(0.11, 0.11, 0.7), CFrame.new(0, 0, -0.35), grey, yoke)
	end

	-- The dials are drawn on the panel's face.
	local dashGui = new("SurfaceGui", {
		Name = "CockpitPanel",
		Adornee = dashPart,
		Face = Enum.NormalId.Back,
		CanvasSize = Vector2.new(660, 225),
		LightInfluence = 0,
		ResetOnSpawn = false,
		Enabled = false,
	}, player:WaitForChild("PlayerGui"))
	local dash = new("Frame", {
		Name = "Dash",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(30, 32, 38),
		BorderSizePixel = 0,
	}, dashGui)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(120, 120, 130)) }, dash)
	local dials = {}
	local function dial(name, x)
		local face = new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, 0.31),
			Size = UDim2.fromScale(0.56, 0.56),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BackgroundColor3 = Color3.fromRGB(10, 12, 16),
			BorderSizePixel = 0,
		}, dash)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, face)
		new("UIStroke", { Color = Color3.fromRGB(150, 156, 168), Thickness = 3 }, face)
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
	dial("Speed", 0.12)
	dial("Heading", 0.31)
	dial("Height", 0.69)
	dial("Fuel", 0.88)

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
			local eye = Vector3.new(0, 1.75, -2.6):Lerp(Vector3.new(0, 2.45, -2.3), turn) * SCALE
			local seat = frame * CFrame.new(eye) * CFrame.Angles(0, math.pi * turn, 0) * CFrame.Angles(math.rad(-3 - 27 * turn), 0, 0)
			view = view:Lerp(seat, weight)
			fieldOfView += (78 - fieldOfView) * weight
			local heading = (math.deg(-state.yaw) % 360 + 360) % 360
			dials.Speed.needle.Rotation = -135 + 270 * math.clamp(state.speed / 160, 0, 1)
			dials.Speed.value.Text = string.format("%d", state.speed)
			dials.Heading.needle.Rotation = heading
			dials.Heading.value.Text = string.format("%03d", math.round(heading) % 360)
			dials.Height.needle.Rotation = -135 + 270 * math.clamp(state.pos.Y / Config.MaxAlt, 0, 1)
			dials.Height.value.Text = string.format("%d", state.pos.Y)
			dials.Fuel.needle.Rotation = -135 + 270 * math.clamp(state.fuel / Config.FuelCapacity, 0, 1)
			dials.Fuel.value.Text = string.format("%d", math.ceil(state.fuel))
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
			local grip = frame * CFrame.new(Vector3.new(0, 0.22, -4.3) * SCALE) * CFrame.Angles(0, 0, -state.turn * math.rad(40)) * CFrame.new(0, 0, -state.climb / Config.ClimbRate * 0.2 * SCALE)
			for _, entry in yoke do
				entry.part.CFrame = grip * entry.offset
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
