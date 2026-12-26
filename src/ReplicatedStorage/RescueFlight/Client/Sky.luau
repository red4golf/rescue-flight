-- The weather as it is seen: storm cells and their cloud, the windsocks, the streaks
-- that show airspeed, and the dark, rain and lightning inside a storm. Also the time
-- of day: sunset and night, the airfields' lamps and the plane's own lights.
-- In Studio this lives at ReplicatedStorage.RescueFlight.Client.Sky.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)
local PlaneModels = require(script.Parent.Parent.PlaneModels)
local new = Ui.new

local Sky = {}

-- ctx: Config, world (the folder to build in), greyBox (the airfields), and mapDisc
-- (draws a disc on the minimap).
function Sky.new(ctx)
	local Config, world, greyBox = ctx.Config, ctx.world, ctx.greyBox
	local sky = {}
	local stormFolder = new("Folder", { Name = "Storm" }, world)
	local stormDiscs = {} -- the storm on the minimap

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
	local function setWindsocks(weather)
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

	-- Draws a day's weather: the storm cells, their mark on the minimap, and the windsocks.
	function sky.draw(weather)
		setWindsocks(weather)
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
			local disc = ctx.mapDisc(cell.Center, cell.Radius, Color3.fromRGB(105, 110, 130), 0)
			disc.ZIndex = 4
			table.insert(stormDiscs, disc)
		end
		for _, streak in streaks do
			streak.pos = nil
		end
	end

	local streakRandom = Random.new()
	local function updateStreaks(dt, state, weather)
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
	local stormGrade = new("ColorCorrectionEffect", { Name = "StormGrade" }, Lighting)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local clearDensity = if atmosphere then atmosphere.Density else 0
	local clearHaze = if atmosphere then atmosphere.Haze else 0
	local stormLook = 0 -- 0 in clear air, 1 deep in the storm

	-- The time of day. Day is the look studio/build_lighting.luau gave the place, read
	-- here as it stands; sunset and night are other values for the same settings, and
	-- one fades into the next. Night is a bright moonlit one: the ground, the sea and
	-- the runways must stay easy to see.
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	local grade = Lighting:FindFirstChild("Grade")
	local rgb = Color3.fromRGB
	local looks = {
		day = {
			Clock = Lighting.ClockTime,
			Brightness = Lighting.Brightness,
			Exposure = Lighting.ExposureCompensation,
			Ambient = Lighting.Ambient,
			Outdoor = Lighting.OutdoorAmbient,
			Air = if atmosphere then atmosphere.Color else rgb(216, 222, 228),
			Decay = if atmosphere then atmosphere.Decay else rgb(128, 146, 172),
			Clouds = if clouds then clouds.Color else rgb(255, 250, 244),
			Tint = if grade then grade.TintColor else Color3.new(1, 1, 1),
			Lamps = 0,
		},
		dusk = {
			Clock = 17.7,
			Brightness = 2.3,
			Exposure = 0.15,
			Ambient = rgb(98, 86, 98),
			Outdoor = rgb(150, 124, 118),
			Air = rgb(236, 190, 156),
			Decay = rgb(214, 120, 84),
			Clouds = rgb(255, 216, 190),
			Tint = rgb(255, 238, 220),
			Lamps = 1,
		},
		night = {
			Clock = 22,
			Brightness = 2.2,
			Exposure = 0.55,
			Ambient = rgb(64, 74, 104),
			Outdoor = rgb(92, 106, 150),
			Air = rgb(74, 88, 124),
			Decay = rgb(34, 44, 76),
			Clouds = rgb(96, 106, 136),
			Tint = rgb(220, 228, 255),
			Lamps = 1,
		},
	}
	local look = table.clone(looks.day) -- what is on screen now
	local lookGoal = looks.day
	local lookSettled = true
	local lampsOn = false

	-- The airfields' own lights. The apron lamps shine down at dusk and at night, and the
	-- runway's edge and threshold lights are drawn bigger, to be found from far off.
	-- A lamp only casts light when the plane is near enough for it to be seen (see
	-- Config.Daylight.LampRange); the lamp's own glow shows from any distance.
	local lampLights, runwayLights = {}, {}
	for _, part in greyBox:GetDescendants() do
		if part:IsA("BasePart") then
			if part.Name == "LampHead" then
				table.insert(lampLights, { at = part.Position, light = new("SpotLight", {
					Face = Enum.NormalId.Bottom,
					Angle = 120,
					Range = 44,
					Brightness = 2.4,
					Color = rgb(255, 236, 196),
					Shadows = false,
					Enabled = false,
				}, part) })
			elseif part.Name == "EdgeLight" or part.Name == "ThresholdLight" then
				table.insert(runwayLights, { part = part, size = part.Size })
			end
		end
	end

	-- The plane's lights: red on the left wingtip, green on the right, white on the
	-- tail, a landing light in the nose for take-off and landing, and a little glow so
	-- that the plane itself can be seen from behind in the dark.
	local planeLights = new("Folder", { Name = "PlaneLights" }, world)
	local function lightPart(name, size, color)
		return new("Part", {
			Name = name,
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(size, size, size),
			Color = color,
			Material = Enum.Material.Neon,
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}, planeLights)
	end
	local navLeft = lightPart("NavLeft", 0.7, rgb(255, 60, 50))
	local navRight = lightPart("NavRight", 0.7, rgb(70, 255, 120))
	local navTail = lightPart("NavTail", 0.6, rgb(255, 250, 235))
	local nose = lightPart("LandingLight", 0.6, rgb(255, 246, 224))
	local landingLight = new("SpotLight", {
		Face = Enum.NormalId.Front,
		Angle = 70,
		Range = 90,
		Brightness = 8,
		Color = rgb(255, 244, 220),
		Shadows = false,
		Enabled = false,
	}, nose)
	local glow = lightPart("Glow", 0.5, Color3.new(1, 1, 1))
	local glowLight = new("PointLight", { Range = 30, Brightness = 0.7, Color = rgb(206, 218, 255), Shadows = false, Enabled = false }, glow)
	-- Where the lights go on each plane, from the plane's centre. A plane drawn from a
	-- mesh is felt for: a thin box is swept in from each side until it touches the mesh,
	-- which finds the wingtips, the tail and the nose whatever the mesh's shape.
	local lightSpots = {}
	local function feel(body, planeCFrame, from, size, toward)
		local only = RaycastParams.new()
		only.FilterType = Enum.RaycastFilterType.Include
		only.FilterDescendantsInstances = { body }
		local hit = workspace:Blockcast(planeCFrame * CFrame.new(from), size, planeCFrame:VectorToWorldSpace(toward), only)
		return hit and planeCFrame:PointToObjectSpace(hit.Position)
	end
	local function spotsFor(key, planeCFrame)
		if not lightSpots[key] then
			local body = nil
			for _, entry in ctx.live.planeParts or {} do
				if entry.part:IsA("MeshPart") and not entry.spin then
					body = entry.part
				end
			end
			if body then
				local half = PlaneModels.halfSpan(ctx.live.planeParts)
				body.CanQuery = true
				local left = feel(body, planeCFrame, Vector3.new(0.5 - half, 60, 0), Vector3.new(0.2, 0.2, 80), Vector3.new(0, -120, 0))
				local right = feel(body, planeCFrame, Vector3.new(half - 0.5, 60, 0), Vector3.new(0.2, 0.2, 80), Vector3.new(0, -120, 0))
				local tail = feel(body, planeCFrame, Vector3.new(0, 0, 80), Vector3.new(0.2, 80, 0.2), Vector3.new(0, 0, -160))
				local front = feel(body, planeCFrame, Vector3.new(0, 0, -80), Vector3.new(0.2, 80, 0.2), Vector3.new(0, 0, 160))
				body.CanQuery = false
				if left and right and tail and front then
					lightSpots[key] = { left = left, right = right, tail = tail, nose = front + Vector3.new(0, -1.5, 1) }
					return lightSpots[key]
				end
			end
			local spots = { left = Vector3.new(-16, 0, 0), right = Vector3.new(16, 0, 0), tail = Vector3.new(0, 3, 12), nose = Vector3.new(0, -0.6, -10) }
			for _, shape in PlaneModels.Shapes[key] do
				local at, size = shape.CFrame.Position, shape.Size
				if shape.Name == "WingTipLeft" then
					spots.left = at - Vector3.new(size.X / 2, 0, 0)
				elseif shape.Name == "WingTipRight" then
					spots.right = at + Vector3.new(size.X / 2, 0, 0)
				elseif shape.Name == "Fin" then
					spots.tail = at + Vector3.new(0, size.Y / 2, size.Z / 2)
				elseif shape.Name == "Cowl" or shape.Name == "NoseCone" then
					spots.nose = at + Vector3.new(0, -size.Y / 2, -size.Z / 2)
				end
			end
			for name, spot in spots do
				spots[name] = spot * Config.PlaneScale
			end
			lightSpots[key] = spots
		end
		return lightSpots[key]
	end

	local lampCheck = 0 -- when the lamps were last looked over
	local function updateLamps(state)
		local now = os.clock()
		if not lampsOn or now - lampCheck < 0.5 then
			return
		end
		lampCheck = now
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		local range = if touch then Config.Daylight.LampRangeTouch else Config.Daylight.LampRange
		for _, lamp in lampLights do
			lamp.light.Enabled = (lamp.at - state.pos).Magnitude < range
		end
	end

	local function setLamps(on)
		lampsOn = on
		lampCheck = 0
		if not on then
			for _, lamp in lampLights do
				lamp.light.Enabled = false
			end
		end
		for _, entry in runwayLights do
			entry.part.Size = if on then entry.size * 2.4 else entry.size
		end
		for _, part in { navLeft, navRight, navTail } do
			part.Transparency = if on then 0 else 1
		end
		glowLight.Enabled = on
		if not on then
			nose.Transparency = 1
			landingLight.Enabled = false
		end
	end

	local function showLook()
		Lighting.ClockTime = look.Clock
		Lighting.Brightness = look.Brightness
		Lighting.ExposureCompensation = look.Exposure
		Lighting.Ambient = look.Ambient
		Lighting.OutdoorAmbient = look.Outdoor
		if atmosphere then
			atmosphere.Color = look.Air
			atmosphere.Decay = look.Decay
		end
		if clouds then
			clouds.Color = look.Clouds
		end
		if grade then
			grade.TintColor = look.Tint
		end
		if (look.Lamps > 0.5) ~= lampsOn then
			setLamps(look.Lamps > 0.5)
		end
	end

	-- Sets the time of day: "day", "dusk" or "night". It fades over a few seconds, or
	-- changes at once when atOnce is true.
	function sky.setTime(key, atOnce)
		lookGoal = looks[key] or looks.day
		lookSettled = false
		if atOnce then
			look = table.clone(lookGoal)
			lookSettled = true
			showLook()
		end
	end

	local function updateDaylight(dt)
		if lookSettled then
			return
		end
		local step = math.min(1, 1.1 * dt)
		local far = false
		for name, goal in lookGoal do
			local now = look[name]
			if typeof(goal) == "Color3" then
				look[name] = now:Lerp(goal, step)
				far = far or math.abs(goal.R - now.R) + math.abs(goal.G - now.G) + math.abs(goal.B - now.B) > 0.01
			else
				look[name] = now + (goal - now) * step
				far = far or math.abs(goal - now) > 0.01
			end
		end
		if not far then
			look = table.clone(lookGoal)
			lookSettled = true
		end
		showLook()
	end

	local function updatePlaneLights(state, planeCFrame, planeKey)
		if not lampsOn or not planeCFrame then
			return
		end
		local spots = spotsFor(planeKey, planeCFrame)
		navLeft.CFrame = planeCFrame * CFrame.new(spots.left)
		navRight.CFrame = planeCFrame * CFrame.new(spots.right)
		navTail.CFrame = planeCFrame * CFrame.new(spots.tail)
		-- Tipped down, so that the beam falls on the runway ahead.
		nose.CFrame = planeCFrame * CFrame.new(spots.nose) * CFrame.Angles(math.rad(-16), 0, 0)
		glow.CFrame = planeCFrame * CFrame.new(0, 9, 4)
		local landing = state.mode == "takeoff" or state.mode == "landing"
		landingLight.Enabled = landing
		nose.Transparency = if landing then 0 else 1
	end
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

	local function updateWeatherLook(dt, state, weather)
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

	-- planeCFrame and planeKey say where the plane is drawn and which plane it is.
	function sky.update(dt, state, weather, planeCFrame, planeKey)
		updateDaylight(dt)
		updateLamps(state)
		updateStreaks(dt, state, weather)
		updateWeatherLook(dt, state, weather)
		updatePlaneLights(state, planeCFrame, planeKey)
	end
	return sky
end

return Sky
