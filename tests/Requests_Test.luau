-- Tests for ReplicatedStorage.RescueFlight.Requests.
-- In Studio this lives at ServerStorage.UnitTest.Cases.Requests_Test and is run by
-- ServerStorage.UnitTest.RunUnitTest during a playtest (see tests/RunUnitTest.luau).
-- Covers what dispatch offers, storm-crossing routes, pay and the words on a request.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local cfg = require(ReplicatedStorage.RescueFlight.Config)
	local FM = require(ReplicatedStorage.RescueFlight.FlightModel)
	local Requests = require(ReplicatedStorage.RescueFlight.Requests)
	local expect = t.expect

	local function reason(key)
		for _, r in cfg.Reasons do
			if r.Key == key then
				return r
			end
		end
		return nil
	end

	-- From every strip and many seeds, the offers are well formed and all different.
	t.test("offers distinct, flyable requests from any strip", function()
		for _, from in cfg.Strips do
			for seed = 1, 40 do
				local requests = Requests.roll(cfg, Random.new(seed), from.Name)
				expect.equal(#requests, cfg.RequestCount)
				local routes, reasons, animals = {}, {}, {}
				for _, request in requests do
					expect.truthy(request.Pickup ~= from.Name)
					expect.truthy(request.Dropoff ~= request.Pickup)
					local route = request.Pickup .. ">" .. request.Dropoff
					expect.falsy(routes[route])
					routes[route] = true
					expect.falsy(reasons[request.Reason.Key])
					reasons[request.Reason.Key] = true
					expect.truthy(#request.Animals >= request.Reason.MinAnimals)
					expect.truthy(#request.Animals <= request.Reason.MaxAnimals)
					for _, animal in request.Animals do
						expect.falsy(animals[animal.Name])
						animals[animal.Name] = true
					end
					expect.truthy(request.Par > 0)
				end
			end
		end
	end)

	-- The same seed gives the same board, so tests and replays can rely on it.
	t.test("the same seed rolls the same requests", function()
		local a = Requests.roll(cfg, Random.new(7), "Home")
		local b = Requests.roll(cfg, Random.new(7), "Home")
		for index, request in a do
			expect.equal(request.Pickup, b[index].Pickup)
			expect.equal(request.Dropoff, b[index].Dropoff)
			expect.equal(request.Reason.Key, b[index].Reason.Key)
			expect.equal(Requests.names(request.Animals), Requests.names(b[index].Animals))
		end
	end)

	-- A straight line through a cell crosses the storm; one that stops short does not.
	t.test("spots a route that runs through the storm", function()
		local weather = { wind = Vector3.zero, cells = { { Center = Vector3.new(0, 0, -1000), Radius = 300 } } }
		expect.truthy(Requests.crossesStorm(weather, Vector3.new(0, 0, 0), Vector3.new(0, 0, -2000)))
		expect.falsy(Requests.crossesStorm(weather, Vector3.new(0, 0, 0), Vector3.new(0, 0, -600)))
		expect.falsy(Requests.crossesStorm(weather, Vector3.new(400, 0, 0), Vector3.new(400, 0, -2000)))
		expect.falsy(Requests.crossesStorm(FM.calmWeather(), Vector3.new(0, 0, 0), Vector3.new(0, 0, -2000)))
	end)

	-- The front lies between Home and Remote, so that route is marked and Home to Diversion is not.
	t.test("marks the requests whose route crosses the front", function()
		local weather = FM.rollWeather(cfg, Random.new(3))
		for seed = 1, 20 do
			for _, request in Requests.roll(cfg, Random.new(seed), "Home", weather) do
				if request.Pickup == "Remote" then
					expect.truthy(request.Stormy)
				elseif request.Dropoff == "Home" then
					expect.falsy(request.Stormy)
				end
			end
		end
	end)

	-- The time bonus is full for an instant flight, gone at par, and never negative.
	t.test("the time bonus runs from its maximum down to nothing at par", function()
		local request = { Reason = reason("overcrowded"), Par = 180 }
		expect.equal(Requests.timeBonus(request, 0), request.Reason.BonusMax)
		expect.equal(Requests.timeBonus(request, 170), 10)
		expect.equal(Requests.timeBonus(request, 180), 0)
		expect.equal(Requests.timeBonus(request, 500), 0)
	end)

	-- Rough landings come off the payout, which never goes below zero.
	t.test("rough landings cost coins but never below zero", function()
		local request = { Reason = reason("overcrowded"), Par = 180 }
		local payout, bonus, penalty = Requests.payout(cfg, request, 180, 1)
		expect.equal(bonus, 0)
		expect.equal(penalty, cfg.RoughLandingPenalty)
		expect.equal(payout, request.Reason.Base - cfg.RoughLandingPenalty)
		expect.equal((Requests.payout(cfg, request, 180, 100)), 0)
	end)

	-- A vet run rewards speed more than any other request.
	t.test("a medical request has the largest time bonus", function()
		for _, r in cfg.Reasons do
			expect.truthy(reason("medical").BonusMax >= r.BonusMax)
		end
	end)

	-- Every reason has words, naming the towns and the animals, in the right number.
	t.test("describes a request in words", function()
		local one = { Reason = reason("medical"), Pickup = "Remote", Dropoff = "Home", Animals = { cfg.Animals[1] } }
		local words = Requests.describe(cfg, one)
		local remote, home = Requests.stripNamed(cfg, "Remote").Town, Requests.stripNamed(cfg, "Home").Town
		expect.equal(words.shelter, remote .. " Animal Shelter")
		expect.equal(words.why, string.format("%s needs a vet that %s does not have. The clinic in %s is ready.", cfg.Animals[1].Name, remote, home))
		expect.equal(words.done, string.format("%s is with the vet in %s.", cfg.Animals[1].Name, home))
		for _, r in cfg.Reasons do
			local many = Requests.describe(cfg, { Reason = r, Pickup = "Remote", Dropoff = "Home", Animals = { cfg.Animals[1], cfg.Animals[2] } })
			expect.truthy(#many.why > 0)
			expect.truthy(string.find(many.done, cfg.Animals[1].Name .. " and " .. cfg.Animals[2].Name, 1, true))
		end
	end)

	-- Names read as a list a person would say.
	t.test("joins names the way a person would", function()
		local a = cfg.Animals
		expect.equal(Requests.names({}), "")
		expect.equal(Requests.names({ a[1] }), a[1].Name)
		expect.equal(Requests.names({ a[1], a[2] }), a[1].Name .. " and " .. a[2].Name)
		expect.equal(Requests.names({ a[1], a[2], a[3] }), string.format("%s, %s and %s", a[1].Name, a[2].Name, a[3].Name))
	end)

	-- A request can make the storm fiercer than the map's usual one.
	t.test("a fiercer storm burns fuel faster", function()
		local function burned(burnFactor)
			local weather = { wind = Vector3.zero, cells = { { Center = Vector3.new(0, 0, -1000), Radius = 300 } }, burnFactor = burnFactor }
			local s = FM.new(cfg, weather)
			s.mode = "flying"
			s.strip = nil
			s.pos = Vector3.new(0, 100, -1000)
			s.speed = cfg.CruiseSpeed
			for _ = 1, 30 do
				FM.step(s, { steer = Vector2.zero, boost = false }, 1 / 30, cfg)
			end
			return cfg.FuelCapacity - s.fuel
		end
		expect.near(burned(nil), cfg.Storm.BurnFactor, 0.01)
		expect.near(burned(4), 4, 0.01)
	end)
end
