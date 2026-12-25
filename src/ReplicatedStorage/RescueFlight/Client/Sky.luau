-- The weather as it is seen: storm cells and their cloud, the windsocks, the streaks
-- that show airspeed, and the dark, rain and lightning inside a storm.
-- In Studio this lives at ReplicatedStorage.RescueFlight.Client.Sky.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")

local Ui = require(script.Parent.Ui)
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

	function sky.update(dt, state, weather)
		updateStreaks(dt, state, weather)
		updateWeatherLook(dt, state, weather)
	end
	return sky
end

return Sky
