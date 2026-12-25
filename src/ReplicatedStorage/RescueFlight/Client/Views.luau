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
	-- The airframe is hidden from inside, and an instrument panel is drawn across the
	-- foot of the screen, under the HUD's buttons.
	local viewButton = ctx.button("ViewButton", "Cockpit", UDim2.new(0.5, 206, 0, 67), UDim2.fromOffset(96, 30), Color3.fromRGB(60, 96, 150))
	viewButton.TextSize = 13
	viewButton:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 8)
	viewButton.Visible = false
	viewAction:WaitForChild("TouchBinding").UIButton = viewButton
	local function toggleView()
		if views.splash or live.mission.phase == "board" or live.mission.done then
			return
		end
		views.inside = not views.inside
		ctx.sounds.play("Click", 0.35)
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
		local want = if views.inside and state.mode ~= "parked" and not live.shot then 1 else 0
		views.weight += (want - views.weight) * math.min(1, 6 * dt)
		local weight = views.weight
		if math.abs(weight - want) < 0.01 then
			weight = want
		end
		panel.Visible = weight > 0.02
		panel.GroupTransparency = 1 - weight
		if weight > 0.02 then
			local seat = planeCFrame * CFrame.new(Vector3.new(0, 1.8, -3) * Config.PlaneScale) * CFrame.Angles(math.rad(-3), 0, 0)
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
			for _, entry in live.planeParts do
				-- All but the propeller's blur, which is seen ahead through the windscreen.
				if not entry.disc then
					entry.part.LocalTransparencyModifier = if hide then 1 else 0
				end
			end
		end
		viewButton.Visible = live.mission.phase ~= "board" and not live.mission.done and live.logbook.Flights > 0 -- not on the first flight
		viewButton.Text = if views.inside then "Chase view" else "Cockpit"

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

	-- Loading: parked beside animals waiting to come aboard, the camera comes round in
	-- front of them, close, with the plane behind, and stays while they hop in.
	do
		local weight, mid, ahead, aside = 0, nil, nil, nil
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
				mid, ahead, aside = centre, FlightModel.forward(state.parkYaw), FlightModel.right(state.parkYaw)
			end
			local want = if mid and not GuiService.ReducedMotionEnabled and (waitingHere or (state.mode == "parked" and os.clock() < live.loadingUntil + 0.5)) then 1 else 0
			weight = math.clamp(weight + (if want == 1 then dt else -dt) / 1.4, 0, 1)
			if weight > 0 and mid then
				local eased = Ui.countEase(weight)
				-- On the plane's side of them, since they stand facing it.
				local from = mid + ahead * 28 - aside * 13 + Vector3.new(0, 7, 0)
				local at = mid:Lerp(state.pos, 0.3)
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
