-- Tests for ReplicatedStorage.RescueFlight.FlightModel.
-- In Studio this lives at ServerStorage.UnitTest.Cases.FlightModel_Test and is run by
-- ServerStorage.UnitTest.RunUnitTest during a playtest (see tests/RunUnitTest.luau).
-- Covers fuel burn, weather, the fuel-out glide, landing capture and parking.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local cfg = require(ReplicatedStorage.RescueFlight.Config)
	local FM = require(ReplicatedStorage.RescueFlight.FlightModel)
	local expect = t.expect

	local DT = 1 / 30
	local IDLE = { steer = Vector2.zero, boost = false }
	local OPEN_SEA = Vector3.new(0, 100, -1000) -- no strip within reach of a short flight

	local function run(s, seconds, input)
		for _ = 1, math.round(seconds / DT) do
			FM.step(s, input or IDLE, DT, cfg)
		end
	end

	-- A plane already cruising, facing away from Home unless told otherwise.
	local function flying(pos, yaw, weather)
		local s = FM.new(cfg, weather)
		s.mode = "flying"
		s.strip = nil
		s.pos = pos or OPEN_SEA
		s.yaw = yaw or 0
		s.speed = cfg.CruiseSpeed
		return s
	end

	local function event(s, name)
		for _, e in s.events do
			if e.name == name then
				return e
			end
		end
		return nil
	end

	-- A new plane waits on the home strip with a full tank.
	t.test("starts parked at Home with a full tank", function()
		local s = FM.new(cfg)
		expect.equal(s.mode, "parked")
		expect.equal(s.strip, cfg.Strips[1].Name)
		expect.equal(s.fuel, cfg.FuelCapacity)
	end)

	-- Take-off is only accepted from the ground.
	t.test("takes off only when parked", function()
		local s = FM.new(cfg)
		expect.truthy(FM.takeoff(s))
		expect.equal(s.mode, "takeoff")
		expect.falsy(FM.takeoff(s))
	end)

	-- The take-off run ends in controlled flight and costs no fuel.
	t.test("take-off reaches flight without burning fuel", function()
		local s = FM.new(cfg)
		FM.takeoff(s)
		for _ = 1, 600 do
			if s.mode ~= "takeoff" then
				break
			end
			FM.step(s, IDLE, DT, cfg)
		end
		expect.equal(s.mode, "flying")
		expect.equal(s.fuel, cfg.FuelCapacity)
	end)

	-- Fuel against load: the pilot chooses how full the tanks are, and weight costs
	-- speed and range.
	t.test("a parked plane fills or drains to the level the pilot asks for", function()
		local s = FM.new(cfg)
		s.fuelTarget = 0.5
		run(s, 5)
		expect.near(s.fuel, cfg.FuelCapacity * 0.5, 0.01)
		s.fuelTarget = 0.75
		run(s, 5)
		expect.near(s.fuel, cfg.FuelCapacity * 0.75, 0.01)
		s.fuelTarget = nil
		run(s, 5)
		expect.equal(s.fuel, cfg.FuelCapacity)
	end)

	t.test("a plane fuelled light is faster and burns less than a full one", function()
		local weight = { cargo = 0, fuelWeight = 300, burnPerPound = 0.0012, speedPerPound = 0.0008 }
		local full, light = flying(), flying()
		full.weight, light.weight = weight, weight
		light.fuel = cfg.FuelCapacity * 0.5
		expect.near(FM.speedFactor(full, cfg), 1, 0.001)
		expect.near(FM.burnFactor(full, cfg), 1, 0.001)
		expect.near(FM.speedFactor(light, cfg), 1.12, 0.001)
		expect.near(FM.burnFactor(light, cfg), 0.82, 0.001)
		run(full, 6)
		run(light, 6)
		expect.truthy(light.speed > full.speed + 5)
		expect.truthy(cfg.FuelCapacity * 0.5 - light.fuel < cfg.FuelCapacity - full.fuel)
	end)

	t.test("animals aboard slow the plane and cost fuel", function()
		local s = flying()
		s.weight = { cargo = 100, fuelWeight = 300, burnPerPound = 0.0012, speedPerPound = 0.0008 }
		expect.near(FM.speedFactor(s, cfg), 0.92, 0.001)
		expect.near(FM.burnFactor(s, cfg), 1.12, 0.001)
	end)

	-- Fuel is measured in seconds of cruise in clear air.
	t.test("cruise burns one unit of fuel a second", function()
		local s = flying()
		run(s, 10)
		expect.near(s.fuel, cfg.FuelCapacity - 10, 0.05)
	end)

	-- Boost trades fuel for speed at the configured rate.
	t.test("boost burns fuel at the boost rate and flies faster", function()
		local s = flying()
		run(s, 10, { steer = Vector2.zero, boost = true })
		expect.near(s.fuel, cfg.FuelCapacity - 10 * cfg.BoostBurn, 0.05)
		expect.truthy(s.speed > cfg.CruiseSpeed)
	end)

	-- Inside a storm cell the plane is slower and thirstier.
	t.test("a storm multiplies fuel burn and slows the plane", function()
		local weather = { wind = Vector3.zero, cells = { { Center = Vector3.new(0, 0, -1500), Radius = 1000 } } }
		local s = flying(OPEN_SEA, 0, weather)
		run(s, 5)
		expect.truthy(s.inStorm)
		expect.near(s.fuel, cfg.FuelCapacity - 5 * cfg.Storm.BurnFactor, 0.05)
		expect.truthy(s.speed < cfg.CruiseSpeed)
	end)

	-- A point is in the storm only when it is inside one of the cells.
	t.test("inStorm is true only inside a cell", function()
		local weather = { wind = Vector3.zero, cells = { { Center = Vector3.new(100, 0, 100), Radius = 50 } } }
		expect.truthy(FM.inStorm(weather, Vector3.new(120, 80, 100)))
		expect.falsy(FM.inStorm(weather, Vector3.new(160, 80, 100)))
		expect.falsy(FM.inStorm(FM.calmWeather(), Vector3.new(100, 0, 100)))
	end)

	-- Wind carries the plane over the ground on top of its airspeed.
	t.test("a tailwind adds to ground speed", function()
		local weather = { wind = Vector3.new(0, 0, -10), cells = {} }
		local s = flying(OPEN_SEA, 0, weather)
		run(s, 1)
		expect.near(s.vel.Z, -(cfg.CruiseSpeed + 10), 0.5)
	end)

	-- Higher up the wind blows harder; below WindAloft.From it is as it was rolled.
	t.test("the wind is stronger aloft", function()
		local weather = { wind = Vector3.new(2, 0, -10), cells = {} }
		expect.equal(FM.windAt(cfg, weather, cfg.WindAloft.From - 20), weather.wind)
		expect.near(FM.windAt(cfg, weather, cfg.WindAloft.To).Z, -10 * (1 + cfg.WindAloft.Gain), 0.01)
		expect.near(FM.windAt(cfg, weather, cfg.WindAloft.To + 500).Z, -10 * (1 + cfg.WindAloft.Gain), 0.01)
		local s = flying(Vector3.new(0, cfg.WindAloft.To, -1000), 0, weather)
		s.ice = 0
		run(s, DT)
		expect.near(s.vel.Z, -(cfg.CruiseSpeed + 10 * (1 + cfg.WindAloft.Gain)), 1)
	end)

	-- Above the freezing level ice builds: slower, thirstier, and in the end the plane
	-- sinks back into warmer air, where it melts.
	t.test("ice builds above the freezing level and melts below it", function()
		local icing = cfg.Icing
		local low = flying()
		run(low, 5)
		expect.equal(low.ice, 0)
		local s = flying(Vector3.new(0, icing.Level + 40, -1000))
		run(s, icing.BuildSeconds / 2)
		expect.near(s.ice, 0.5, 0.02)
		expect.truthy(s.speed < cfg.CruiseSpeed * 0.95)
		expect.near(s.pos.Y, icing.Level + 40, 0.5) -- still holding its height
		local fuel = s.fuel
		run(s, 1)
		expect.truthy(fuel - s.fuel > 1.2) -- burning more than a clean plane's 1 a second
		-- Held up there, the ice wins: the plane comes down however hard the pilot climbs.
		run(s, icing.BuildSeconds, { steer = Vector2.new(0, 1), boost = false })
		expect.truthy(s.pos.Y < icing.Level + 40)
		s.fuel = cfg.FuelCapacity -- this is about ice, not about running dry
		run(s, 40)
		expect.truthy(s.pos.Y <= icing.Level + 0.5)
		expect.truthy(s.ice < icing.HeavyAbove)
		-- Down in warm air it all melts.
		s.pos = Vector3.new(0, 100, -1000)
		s.fuel = cfg.FuelCapacity
		run(s, icing.MeltSeconds + 1)
		expect.equal(s.ice, 0)
		expect.near(s.speed, cfg.CruiseSpeed, 1)
	end)

	t.test("ice builds faster inside a storm", function()
		local icing = cfg.Icing
		local weather = { wind = Vector3.zero, cells = { { Center = Vector3.new(0, 0, -1500), Radius = 1000 } } }
		local s = flying(Vector3.new(0, icing.Level + 40, -1000), 0, weather)
		run(s, 2)
		expect.near(s.ice, 2 / icing.BuildSeconds * icing.StormBuild, 0.03)
	end)

	-- The same seed must give the same mission, so a mission can be replayed.
	t.test("rollWeather is repeatable for a seed and stays within the configured ranges", function()
		local a = FM.rollWeather(cfg, Random.new(42))
		local b = FM.rollWeather(cfg, Random.new(42))
		expect.equal(#a.cells, cfg.Weather.CellCount)
		expect.equal(a.wind, b.wind)
		for index, cell in a.cells do
			expect.equal(cell.Center, b.cells[index].Center)
		end
		expect.truthy(-a.wind.Z >= cfg.Weather.HeadwindMin and -a.wind.Z <= cfg.Weather.HeadwindMax)
		expect.truthy(math.abs(a.wind.X) <= cfg.Weather.CrosswindMax)
	end)

	-- Running dry is never a crash: the plane glides to the nearest strip and parks.
	t.test("out of fuel glides to the nearest strip", function()
		local s = flying()
		s.fuel = 0.5
		run(s, 1)
		expect.equal(s.mode, "gliding")
		expect.equal(event(s, "fuelOut").strip, "Home")
		local lowest = s.fuel
		for _ = 1, 3000 do
			if s.mode == "parked" then
				break
			end
			FM.step(s, IDLE, DT, cfg)
			lowest = math.min(lowest, s.fuel)
		end
		expect.equal(s.mode, "parked")
		expect.equal(s.strip, "Home")
		expect.truthy(event(s, "glidedIn"))
		expect.truthy(lowest >= 0)
	end)

	-- Home runs along Z; its near threshold is at z = 200 when flying towards -Z.
	local function onHomeApproach(offsetX, altitude)
		return flying(Vector3.new(offsetX, altitude or 60, 400), 0)
	end

	-- Lined up inside the last gate, the assist lands the plane smoothly.
	t.test("a lined-up approach is captured and lands smoothly", function()
		local s = onHomeApproach(0)
		run(s, 30)
		expect.truthy(event(s, "captured"))
		local landed = event(s, "landed")
		expect.equal(landed.strip, "Home")
		expect.truthy(landed.smooth)
		expect.equal(s.mode, "parked")
		expect.equal(s.strip, "Home")
	end)

	-- Off the centreline the assist still lands, but it counts as rough.
	t.test("an off-centre approach lands rough", function()
		local s = onHomeApproach(cfg.SmoothHalfWidth + 30)
		run(s, 30)
		expect.equal(event(s, "landed").smooth, false)
	end)

	-- Off the centreline the assist waits, so the pilot has time to line up.
	t.test("an off-centre plane is left to the pilot until the last chance", function()
		-- 360 studs short of the threshold: inside the funnel, outside the last chance.
		local s = flying(Vector3.new(cfg.SmoothHalfWidth + 30, 60, 560), 0)
		run(s, 1)
		expect.equal(s.mode, "flying")
		expect.falsy(event(s, "captured"))
	end)

	-- Flying over a strip at height must not trigger a landing.
	t.test("no capture above the capture altitude", function()
		local s = onHomeApproach(0, cfg.CaptureMaxAlt + 30)
		run(s, 2, { steer = Vector2.new(0, 1), boost = false })
		expect.equal(s.mode, "flying")
		expect.falsy(event(s, "captured"))
	end)

	-- A parked plane refuels for free, up to the tank size and no further.
	t.test("parked planes refuel to capacity", function()
		local s = FM.new(cfg)
		s.fuel = 10
		run(s, 5)
		expect.equal(s.fuel, cfg.FuelCapacity)
	end)

	-- With somewhere to go on to, the plane parks facing along the runway that way.
	t.test("parks facing the onward destination, or turns round without one", function()
		local onward = onHomeApproach(0)
		onward.destination = Vector3.new(0, 0, -5000)
		run(onward, 30)
		expect.near(FM.angleDiff(onward.parkYaw, 0), 0, 0.01)

		local back = onHomeApproach(0)
		run(back, 30)
		expect.near(math.abs(FM.angleDiff(back.parkYaw, 0)), math.pi, 0.01)
	end)

	-- The approach readout drives the HUD cue and the lit gates.
	t.test("approach reports alignment and which side the plane is on", function()
		local centred = FM.approach(onHomeApproach(0), cfg, 1500)
		expect.equal(centred.strip.Name, "Home")
		expect.truthy(centred.aligned)

		local right = FM.approach(onHomeApproach(80), cfg, 1500)
		expect.falsy(right.aligned)
		expect.near(right.lateral, 80, 0.01)

		expect.equal(FM.approach(flying(), cfg, 300), nil)
	end)

	-- Height stays inside the flying band whatever the stick does.
	t.test("altitude is clamped to the flying band", function()
		local up = flying()
		run(up, 15, { steer = Vector2.new(0, 1), boost = false })
		expect.equal(up.pos.Y, cfg.MaxAlt)

		local down = flying()
		run(down, 15, { steer = Vector2.new(0, -1), boost = false })
		expect.equal(down.pos.Y, cfg.MinAlt)
	end)

	-- Flying down the approach of a strip the pilot has not chosen must not land there.
	t.test("an unarmed strip does not capture the plane", function()
		local s = onHomeApproach(0)
		s.armed = { Remote = true }
		run(s, 3)
		expect.equal(s.mode, "flying")
		expect.falsy(event(s, "captured"))
	end)

	-- Arming a strip lets the assist take the plane there.
	t.test("an armed strip captures the plane", function()
		local s = onHomeApproach(0)
		s.armed = { Home = true }
		run(s, 1)
		expect.equal(event(s, "captured").strip, "Home")
	end)

	-- New pilots fly by day; after that a seed always gives the same time of day, and
	-- over many seeds every time of day comes up.
	t.test("the time of day is fixed by the seed, and day for new pilots", function()
		local seen = {}
		for seed = 1, 200 do
			expect.equal(FM.rollDaylight(cfg, seed, 0).Key, "day")
			local time = FM.rollDaylight(cfg, seed, cfg.Daylight.AfterFlights)
			expect.equal(FM.rollDaylight(cfg, seed, cfg.Daylight.AfterFlights + 5).Key, time.Key)
			seen[time.Key] = true
		end
		for _, time in cfg.Daylight.Times do
			expect.truthy(seen[time.Key])
		end
	end)

	-- Heading differences wrap the short way round.
	t.test("angleDiff wraps to the short way round", function()
		expect.near(FM.angleDiff(math.rad(350), math.rad(10)), math.rad(-20), 1e-6)
		expect.near(FM.angleDiff(math.rad(10), math.rad(350)), math.rad(20), 1e-6)
	end)
end
