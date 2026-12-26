-- Arcade flight model for the grey-box prototype.
-- Pure state stepping: no instances, no input reading, no rendering.
-- Modes: parked, takeoff, flying, landing (assist), gliding (out of fuel).
-- Hazards: storm cells (slower, thirstier), wind (stronger with height), ice on the
-- wings above the freezing level, and running out of fuel.

local FlightModel = {}

local TAU = math.pi * 2

local function forward(yaw)
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

local function right(yaw)
	return Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
end

local function angleDiff(a, b)
	return (a - b + math.pi) % TAU - math.pi
end

local function yawOf(dir)
	return math.atan2(-dir.X, -dir.Z)
end

local function flatDistance(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function approach(value, target, rate, dt)
	return value + (target - value) * math.min(1, rate * dt)
end

FlightModel.forward = forward
FlightModel.right = right
FlightModel.angleDiff = angleDiff
FlightModel.yawOf = yawOf
FlightModel.flatDistance = flatDistance

function FlightModel.calmWeather()
	return { wind = Vector3.zero, cells = {} }
end

-- Rolls one mission's weather: a storm front of overlapping cells running west to
-- east across the route, and a wind that is a headwind on the way home.
function FlightModel.rollWeather(cfg, rng)
	local w = cfg.Weather
	local cells = {}
	local x = rng:NextNumber(w.WestEndMin, w.WestEndMax)
	local z = rng:NextNumber(w.FrontZMin, w.FrontZMax)
	for _ = 1, w.CellCount do
		table.insert(cells, {
			Center = Vector3.new(x, 0, z + rng:NextNumber(-w.ZJitter, w.ZJitter)),
			Radius = w.CellRadius,
		})
		x += rng:NextNumber(w.SpacingMin, w.SpacingMax)
	end
	local wind = Vector3.new(
		rng:NextNumber(-w.CrosswindMax, w.CrosswindMax),
		0,
		-rng:NextNumber(w.HeadwindMin, w.HeadwindMax)
	)
	return { wind = wind, cells = cells }
end

-- The time of day for the board dealt from a seed: one of cfg.Daylight.Times. It has
-- its own roll, so that the weather and the requests a seed gives stay as they were.
function FlightModel.rollDaylight(cfg, seed, flights)
	local daylight = cfg.Daylight
	if flights < daylight.AfterFlights then
		return daylight.Times[1]
	end
	local total = 0
	for _, time in daylight.Times do
		total += time.Chance
	end
	local roll = Random.new(seed * 31 + 17):NextNumber() * total
	for _, time in daylight.Times do
		roll -= time.Chance
		if roll < 0 then
			return time
		end
	end
	return daylight.Times[1]
end

function FlightModel.inStorm(weather, pos)
	for _, cell in weather.cells do
		if flatDistance(pos, cell.Center) < cell.Radius then
			return true
		end
	end
	return false
end

-- The wind at a height: it blows harder higher up (cfg.WindAloft).
function FlightModel.windAt(cfg, weather, height)
	local aloft = cfg.WindAloft
	if not aloft then
		return weather.wind
	end
	local rise = math.clamp((height - aloft.From) / (aloft.To - aloft.From), 0, 1)
	return weather.wind * (1 + aloft.Gain * rise)
end

function FlightModel.new(cfg, weather)
	local home = cfg.Strips[1]
	local start = home.Center - forward(home.Yaw) * (home.Length / 4)
	local pos = Vector3.new(start.X, cfg.GroundY, start.Z)
	return {
		mode = "parked",
		pos = pos,
		yaw = home.Yaw,
		pitch = 0,
		roll = 0,
		speed = 0,
		turn = 0,
		climb = 0,
		fuel = cfg.FuelCapacity,
		strip = home.Name,
		parkPos = pos,
		parkYaw = home.Yaw,
		vel = Vector3.zero,
		weather = weather or FlightModel.calmWeather(),
		inStorm = false,
		ice = 0, -- on the wings: 0 is none, 1 is all they can carry
		boosting = false,
		captureLock = 0,
		events = {},
	}
end

-- Weight. s.weight (optional, set by the mission) is { cargo, fuelWeight, burnPerPound,
-- speedPerPound }: the pounds of animals aboard, what full tanks weigh, and what each
-- pound costs. The plane is measured against full tanks and an empty cabin, so it is
-- heavier than that with animals aboard and lighter as the tanks empty.
function FlightModel.extraWeight(s, cfg)
	local w = s.weight
	if not w then
		return 0
	end
	return w.cargo - w.fuelWeight * (1 - s.fuel / cfg.FuelCapacity)
end

-- How much faster than usual the fuel goes at this weight. Without s.weight it is
-- s.loadBurn, a plain multiplier.
function FlightModel.burnFactor(s, cfg)
	local w = s.weight
	if not w then
		return s.loadBurn or 1
	end
	return math.max(0.5, 1 + FlightModel.extraWeight(s, cfg) * w.burnPerPound)
end

-- How much of its usual speed the plane makes at this weight.
function FlightModel.speedFactor(s, cfg)
	local w = s.weight
	if not w then
		return 1
	end
	return math.clamp(1 - FlightModel.extraWeight(s, cfg) * w.speedPerPound, 0.75, 1.25)
end

function FlightModel.nearestStrip(cfg, pos)
	local best, bestDist = nil, math.huge
	for _, strip in cfg.Strips do
		local d = flatDistance(pos, strip.Center)
		if d < bestDist then
			best, bestDist = strip, d
		end
	end
	return best, bestDist
end

function FlightModel.takeoff(s)
	if s.mode ~= "parked" then
		return false
	end
	s.mode = "takeoff"
	s.strip = nil
	s.captureLock = 8
	return true
end

-- How the plane sits relative to one end of a runway. `along` is negative before the
-- threshold. `lateral` is positive when the plane is to the right of the approach
-- path. `angle` is positive when the nose points left of the runway heading.
local function approachTo(s, strip, sign)
	local fwd = forward(strip.Yaw) * sign
	local side = right(strip.Yaw) * sign
	local threshold = strip.Center - fwd * (strip.Length / 2)
	local rel = s.pos - threshold
	local landingYaw = yawOf(fwd)
	return {
		strip = strip,
		sign = sign,
		fwd = fwd,
		side = side,
		yaw = landingYaw,
		along = rel:Dot(fwd),
		lateral = rel:Dot(side),
		angle = angleDiff(s.yaw, landingYaw),
	}
end

-- The runway end the plane is flying an approach to, if any: within `range` of the
-- threshold, roughly in front of it and roughly facing it. `aligned` means a capture
-- from here would count as a smooth landing.
function FlightModel.approach(s, cfg, range)
	local best = nil
	for _, strip in cfg.Strips do
		for _, sign in { 1, -1 } do
			local a = approachTo(s, strip, sign)
			local onApproach = a.along > -range and a.along < 0 and math.abs(a.lateral) < 300 and math.abs(a.angle) < math.rad(70)
			if onApproach and (not best or a.along > best.along) then
				a.aligned = math.abs(a.lateral) < cfg.SmoothHalfWidth and math.abs(a.angle) < cfg.SmoothMaxAngle
				best = a
			end
		end
	end
	return best
end

-- Looks for a runway whose approach funnel the plane is inside and lined up with.
-- s.armed (optional, set by the mission) is a set of strip names the pilot means to
-- land at, so that flying past another strip does not land there by accident.
local function findCapture(s, cfg)
	if s.pos.Y > cfg.CaptureMaxAlt then
		return nil
	end
	for _, strip in cfg.Strips do
		-- With s.armed set, only the strips named in it can take the plane.
		if s.armed and not s.armed[strip.Name] then
			continue
		end
		for _, sign in { 1, -1 } do
			local a = approachTo(s, strip, sign)
			local fwd, side, landingYaw = a.fwd, a.side, a.yaw
			local along = a.along
			local lateral = math.abs(a.lateral)
			local angle = math.abs(a.angle)
			-- A plane already lined up is taken at once. One that is in the funnel but not
			-- lined up is left to the pilot until the last chance, so there is time to make
			-- it a smooth landing.
			local smooth = lateral < cfg.SmoothHalfWidth and angle < cfg.SmoothMaxAngle
			local inFunnel = along > -cfg.CaptureDistance and along < 0 and lateral < cfg.CaptureHalfWidth and angle < cfg.CaptureMaxAngle
			if inFunnel and (smooth or along > -(cfg.CaptureLastChance or cfg.CaptureDistance)) then
				local stop = strip.Center + fwd * (strip.Length / 4)
				stop = Vector3.new(stop.X, cfg.GroundY, stop.Z)
				local startDist = -(s.pos - stop):Dot(fwd)
				return {
					strip = strip.Name,
					fwd = fwd,
					side = side,
					yaw = landingYaw,
					stop = stop,
					startAlt = s.pos.Y,
					startDist = startDist,
					rollout = strip.Length * 0.6,
					smooth = smooth,
				}
			end
		end
	end
	return nil
end

local function stepParked(s, dt, cfg)
	s.speed = 0
	s.vel = Vector3.zero
	s.boosting = false
	s.pitch = approach(s.pitch, 0, 4, dt)
	s.roll = approach(s.roll, 0, 4, dt)
	s.pos = s.pos:Lerp(s.parkPos, math.min(1, 2 * dt))
	s.yaw += angleDiff(s.parkYaw, s.yaw) * math.min(1, 2 * dt)
	-- s.fuelTarget (optional) is how full the pilot wants the tanks, 0 to 1; fuel is
	-- pumped in or drained off to match.
	local target = cfg.FuelCapacity * (s.fuelTarget or 1)
	if s.fuel < target then
		s.fuel = math.min(target, s.fuel + cfg.RefuelRate * dt)
	else
		s.fuel = math.max(target, s.fuel - cfg.RefuelRate * dt)
	end
end

local function stepTakeoff(s, dt, cfg)
	s.speed = math.min(cfg.CruiseSpeed, s.speed + cfg.CruiseSpeed / 3 * dt)
	local y = s.pos.Y
	if s.speed > cfg.CruiseSpeed * 0.6 then
		y += 20 * dt
		s.pitch = approach(s.pitch, math.rad(12), 3, dt)
	end
	s.vel = forward(s.yaw) * s.speed
	local p = s.pos + s.vel * dt
	s.pos = Vector3.new(p.X, y, p.Z)
	if y >= cfg.MinAlt + 15 then
		s.mode = "flying"
		s.climb = 20
	end
end

local function stepFlying(s, input, dt, cfg)
	local storm = cfg.Storm
	s.inStorm = FlightModel.inStorm(s.weather, s.pos)
	s.boosting = input.boost and s.fuel > 0

	local targetSpeed = if s.boosting then cfg.BoostSpeed else cfg.CruiseSpeed
	if s.inStorm then
		targetSpeed *= storm.SpeedFactor
	end
	targetSpeed *= FlightModel.speedFactor(s, cfg)
	-- Ice builds above the freezing level, faster in storm cloud, and melts below it.
	local icing = cfg.Icing
	local ice = s.ice or 0
	if icing then
		if s.pos.Y > icing.Level then
			ice = math.min(1, ice + dt / icing.BuildSeconds * (if s.inStorm then icing.StormBuild else 1))
		else
			ice = math.max(0, ice - dt / icing.MeltSeconds)
		end
		s.ice = ice
		targetSpeed *= 1 - icing.SpeedLoss * ice
	end
	s.speed = approach(s.speed, targetSpeed, cfg.SpeedResponse, dt)

	s.turn = approach(s.turn, input.steer.X, 6, dt)
	s.yaw -= s.turn * cfg.TurnRate * dt
	s.climb = approach(s.climb, input.steer.Y * cfg.ClimbRate, 3, dt)
	if icing and ice > icing.HeavyAbove then
		-- Too much ice to hold height: the plane sinks, whatever the pilot asks.
		s.climb = math.min(s.climb, -icing.SinkRate * (ice - icing.HeavyAbove) / (1 - icing.HeavyAbove))
	end
	s.roll = -s.turn * math.rad(40)
	s.pitch = approach(s.pitch, s.climb / cfg.ClimbRate * math.rad(15), 5, dt)

	s.vel = forward(s.yaw) * s.speed + FlightModel.windAt(cfg, s.weather, s.pos.Y)
	local p = s.pos + s.vel * dt
	local y = math.clamp(s.pos.Y + s.climb * dt, cfg.MinAlt, cfg.MaxAlt)
	s.pos = Vector3.new(p.X, y, p.Z)

	local burn = (if s.boosting then cfg.BoostBurn else 1) * FlightModel.burnFactor(s, cfg)
	if s.inStorm then
		-- A request can make the storm fiercer than usual (weather.burnFactor).
		burn *= s.weather.burnFactor or storm.BurnFactor
	end
	if icing then
		burn *= 1 + icing.BurnGain * ice
	end
	s.fuel -= burn * dt

	s.captureLock = math.max(0, s.captureLock - dt)
	if s.captureLock <= 0 then
		local capture = findCapture(s, cfg)
		if capture then
			s.mode = "landing"
			s.land = capture
			s.inStorm = false
			s.boosting = false
			table.insert(s.events, { name = "captured", strip = capture.strip, smooth = capture.smooth })
			return
		end
	end

	if s.fuel <= 0 then
		s.fuel = 0
		s.mode = "gliding"
		s.boosting = false
		s.inStorm = false
		s.glideStrip = FlightModel.nearestStrip(cfg, s.pos)
		table.insert(s.events, { name = "fuelOut", strip = s.glideStrip.Name })
	end
end

local function stepLanding(s, dt, cfg)
	local land = s.land
	local rel = s.pos - land.stop
	local along = -rel:Dot(land.fwd) -- distance still to run to the stop point
	local lateral = rel:Dot(land.side) * math.exp(-2.5 * dt)

	s.speed = math.clamp(along * 0.7, 10, math.max(10, s.speed))
	along -= s.speed * dt

	local airborne = math.clamp((along - land.rollout) / math.max(1, land.startDist - land.rollout), 0, 1)
	local y = cfg.GroundY + (land.startAlt - cfg.GroundY) * airborne
	local p = land.stop - land.fwd * along + land.side * lateral
	s.pos = Vector3.new(p.X, y, p.Z)
	s.vel = land.fwd * s.speed
	s.yaw += angleDiff(land.yaw, s.yaw) * math.min(1, 3 * dt)
	s.roll = approach(s.roll, 0, 4, dt)
	s.pitch = approach(s.pitch, if airborne > 0 then math.rad(4) else 0, 3, dt)

	if along <= 1.5 then
		s.mode = "parked"
		s.strip = land.strip
		s.parkPos = s.pos
		-- Park facing whichever way along the runway leads on to the next stop
		-- (s.destination, set by the mission). With none, turn round.
		local onward = s.destination ~= nil and (s.destination - s.pos):Dot(land.fwd) > 0
		s.parkYaw = if onward then land.yaw else land.yaw + math.pi
		table.insert(s.events, { name = "landed", strip = land.strip, smooth = land.smooth })
		s.land = nil
	end
end

local function stepGliding(s, dt, cfg)
	local strip = s.glideStrip
	local to = strip.Center - s.pos
	local dist = flatDistance(strip.Center, s.pos)
	local wanted = yawOf(Vector3.new(to.X, 0, to.Z))
	local turn = math.clamp(angleDiff(wanted, s.yaw), -cfg.TurnRate * dt, cfg.TurnRate * dt)
	s.yaw += turn
	s.speed = approach(s.speed, cfg.GlideSpeed, 1, dt)
	s.roll = approach(s.roll, 0, 3, dt)
	s.pitch = approach(s.pitch, math.rad(-4), 3, dt)

	local step = s.speed * dt
	local y = s.pos.Y - (s.pos.Y - cfg.GroundY) * math.min(1, step / math.max(dist, 1))
	s.vel = forward(s.yaw) * s.speed
	local p = s.pos + s.vel * dt
	s.pos = Vector3.new(p.X, y, p.Z)

	if dist < 90 then
		s.mode = "parked"
		s.strip = strip.Name
		s.parkPos = Vector3.new(strip.Center.X, cfg.GroundY, strip.Center.Z)
		s.parkYaw = s.yaw
		s.glideStrip = nil
		table.insert(s.events, { name = "glidedIn", strip = strip.Name })
	end
end

-- input = { steer = Vector2 (x right, y climb), boost = boolean }
function FlightModel.step(s, input, dt, cfg)
	if s.mode ~= "flying" and cfg.Icing and (s.ice or 0) > 0 then
		s.ice = math.max(0, s.ice - dt / cfg.Icing.MeltSeconds) -- on the way down, or on the ground
	end
	if s.mode == "parked" then
		stepParked(s, dt, cfg)
	elseif s.mode == "takeoff" then
		stepTakeoff(s, dt, cfg)
	elseif s.mode == "flying" then
		stepFlying(s, input, dt, cfg)
	elseif s.mode == "landing" then
		stepLanding(s, dt, cfg)
	elseif s.mode == "gliding" then
		stepGliding(s, dt, cfg)
	end
end

function FlightModel.cframe(s)
	return CFrame.new(s.pos) * CFrame.Angles(0, s.yaw, 0) * CFrame.Angles(s.pitch, 0, 0) * CFrame.Angles(0, 0, s.roll)
end

return FlightModel
