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
					expect.truthy(#request.Animals >= 1)
					expect.truthy(#request.Animals <= request.Reason.MaxAnimals)
					expect.truthy(request.Trips <= request.Reason.MaxTrips)
					expect.equal(request.Trips, #Requests.trips(cfg, request.Animals))
					for _, animal in request.Animals do
						expect.falsy(animals[animal.Name])
						animals[animal.Name] = true
						expect.truthy(request.Moods[animal.Name] == "scared" or request.Moods[animal.Name] == "playful")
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

	-- The front lies between Home and Remote, so that route is marked; the strips south of
	-- the front are not cut off from Home by it.
	t.test("marks the requests whose route crosses the front", function()
		local weather = FM.rollWeather(cfg, Random.new(3))
		for seed = 1, 20 do
			for _, request in Requests.roll(cfg, Random.new(seed), "Home", weather) do
				if request.Pickup == "Remote" then
					expect.truthy(request.Stormy)
				elseif (request.Pickup == "Diversion" or request.Pickup == "Seal") and request.Dropoff == "Home" then
					expect.falsy(request.Stormy)
				end
			end
		end
	end)

	-- Towns too far apart for one hop are left to the relays.
	t.test("no request asks for a loaded hop longer than MaxLeg", function()
		for _, strip in cfg.Strips do
			for seed = 1, 20 do
				local requests = Requests.roll(cfg, Random.new(seed), strip.Name)
				expect.equal(#requests, cfg.RequestCount)
				for _, request in requests do
					local leg = FM.flatDistance(Requests.stripNamed(cfg, request.Pickup).Center, Requests.stripNamed(cfg, request.Dropoff).Center)
					expect.truthy(leg <= cfg.MaxLeg)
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

	local function animal(name)
		for _, a in cfg.Animals do
			if a.Name == name then
				return a
			end
		end
		return nil
	end

	-- Every load fits the plane, and between them the loads carry every animal once.
	t.test("splits animals into loads the plane can carry", function()
		local liftable = cfg.Planes[1].Payload - cfg.Planes[1].PilotWeight
		local loads = Requests.trips(cfg, cfg.Animals)
		local seen, count = {}, 0
		for _, load in loads do
			local spaces, weight = Requests.loadOf(load)
			expect.truthy(spaces <= cfg.Planes[1].Spaces)
			expect.truthy(weight <= liftable)
			for _, a in load do
				expect.falsy(seen[a.Name])
				seen[a.Name] = true
				count += 1
			end
		end
		expect.equal(count, #cfg.Animals)
	end)

	-- Two small animals share a trip; two large dogs cannot.
	t.test("small animals share a trip and large dogs do not", function()
		expect.equal(#Requests.trips(cfg, { animal("Pepper"), animal("Juniper") }), 1)
		expect.equal(#Requests.trips(cfg, { animal("Moose"), animal("Scout") }), 2)
		expect.equal(#Requests.trips(cfg, { animal("Moose"), animal("Pepper") }), 2)
		expect.equal(#Requests.trips(cfg, {}), 0)
	end)

	-- A second trip flies the leg three times and is paid for.
	t.test("a second trip adds distance and pay", function()
		local found = false
		for seed = 1, 60 do
			for _, request in Requests.roll(cfg, Random.new(seed), "Home") do
				local leg = FM.flatDistance(Requests.stripNamed(cfg, request.Pickup).Center, Requests.stripNamed(cfg, request.Dropoff).Center)
				local out = FM.flatDistance(cfg.Strips[1].Center, Requests.stripNamed(cfg, request.Pickup).Center)
				expect.near(request.Distance, out + leg * (2 * request.Trips - 1), 0.01)
				expect.equal(request.Pay, request.Reason.Base + (request.Trips - 1) * cfg.ExtraTripPay)
				found = found or request.Trips == 2
			end
		end
		expect.truthy(found)
	end)

	-- Weight costs range: a loaded plane burns faster, an empty one does not.
	t.test("a heavier load burns fuel faster", function()
		expect.equal(Requests.loadBurn(cfg, {}), 1)
		expect.truthy(Requests.loadBurn(cfg, { animal("Moose") }) > Requests.loadBurn(cfg, { animal("Juniper") }))
		local s = FM.new(cfg)
		s.mode = "flying"
		s.strip = nil
		s.pos = Vector3.new(0, 100, -1000)
		s.speed = cfg.CruiseSpeed
		s.loadBurn = 1.5
		for _ = 1, 30 do
			FM.step(s, { steer = Vector2.zero, boost = false }, 1 / 30, cfg)
		end
		expect.near(cfg.FuelCapacity - s.fuel, 1.5, 0.01)
	end)

	-- A scared animal settles in clear air, a storm undoes it, and it never leaves 0 to 1.
	t.test("animals settle in clear air and are unsettled by a storm", function()
		local calm = Requests.startCalm("scared")
		expect.equal(calm, 0)
		expect.equal(Requests.startCalm("playful"), 1)
		calm = Requests.settle(cfg, calm, cfg.Temperament.SettleSeconds / 2, false)
		expect.near(calm, 0.5, 1e-6)
		expect.equal(Requests.settle(cfg, calm, 1000, false), 1)
		expect.truthy(Requests.settle(cfg, 1, 5, true) < 1)
		expect.equal(Requests.settle(cfg, 0.1, 1000, true), 0)
		expect.near(Requests.jolt(cfg, 1), 1 - cfg.Temperament.RoughLanding, 1e-6)
		expect.equal(Requests.jolt(cfg, 0), 0)
	end)

	-- Gentle flying settles an animal; holding the controls hard over unsettles it.
	t.test("smooth flying settles animals and rough handling unsettles them", function()
		local tm = cfg.Temperament
		expect.equal(Requests.handling(cfg, 0, false), 0)
		expect.equal(Requests.handling(cfg, tm.GentleSteer, false), 0)
		expect.equal(Requests.handling(cfg, 1, false), 1)
		expect.equal(Requests.handling(cfg, 0, true), tm.BoostRough)
		local gentle = Requests.settle(cfg, 0.5, 1, false, 0)
		local busy = Requests.settle(cfg, 0.5, 1, false, tm.RoughAbove / 2)
		local rough = Requests.settle(cfg, 0.5, 1, false, 1)
		expect.truthy(gentle > busy)
		expect.truthy(busy > 0.5)
		expect.near(rough, 0.5 - tm.RoughUnsettle, 1e-6)
		-- Rough handling in a storm is worse than either alone.
		expect.truthy(Requests.settle(cfg, 0.5, 1, true, 1) < rough)
		expect.truthy(Requests.settle(cfg, 0.5, 1, true, 1) < Requests.settle(cfg, 0.5, 1, true, 0))
	end)

	-- A treat calms an animal, but never past relaxed.
	t.test("a treat calms an animal", function()
		expect.near(Requests.treat(cfg, 0), cfg.Temperament.TreatCalm, 1e-6)
		expect.equal(Requests.treat(cfg, 0.9), 1)
	end)

	-- A relaxed animal is never sick; a very nervous one may be; bumps make it likelier.
	t.test("only unsettled animals can be sick, and bumps make it likelier", function()
		local tm = cfg.Temperament
		expect.equal(Requests.sickChance(cfg, 1, true, 1), 0)
		expect.equal(Requests.sickChance(cfg, 0.6, false, 0), 0)
		expect.near(Requests.sickChance(cfg, 0, false, 0), tm.SickNervous, 1e-6)
		expect.truthy(Requests.sickChance(cfg, 0.6, true, 0) > 0)
		expect.truthy(Requests.sickChance(cfg, 0.6, false, 1) > 0)
		expect.truthy(Requests.sickChance(cfg, 0, true, 0) > Requests.sickChance(cfg, 0.6, true, 0))
	end)

	-- Cleaning up after a sick animal comes off the payout.
	t.test("a sick animal costs a cleaning fee", function()
		local request = { Reason = reason("overcrowded"), Par = 180, Pay = 100 }
		local payout, _, _, _, cleanup = Requests.payout(cfg, request, 180, 0, 0, 2)
		expect.equal(cleanup, 2 * cfg.Temperament.CleanupPenalty)
		expect.equal(payout, 100 - cleanup)
	end)

	-- Only an animal that is fully settled counts as arriving relaxed.
	t.test("describes how an animal arrives", function()
		expect.truthy(select(2, Requests.arrival("scared", 1)))
		expect.truthy(select(2, Requests.arrival("playful", 1)))
		expect.falsy(select(2, Requests.arrival("scared", 0.7)))
		expect.falsy(select(2, Requests.arrival("playful", 0.7)))
		expect.equal((Requests.arrival("scared", 0.2)), "is still nervous")
		expect.equal((Requests.arrival("scared", 0.7)), "settled down on the way")
	end)

	-- Each relaxed arrival adds the care bonus to the payout.
	t.test("relaxed arrivals add a care bonus", function()
		local request = { Reason = reason("overcrowded"), Par = 180, Pay = 140 }
		local payout, bonus, penalty, care = Requests.payout(cfg, request, 180, 0, 2)
		expect.equal(care, 2 * cfg.Temperament.CareBonus)
		expect.equal(payout, 140 + care)
		expect.equal(bonus + penalty, 0)
	end)

	-- A new pilot's first request is the gentlest there is.
	t.test("the first flight is one friendly animal on the shortest route", function()
		local request = Requests.firstFlight(cfg, "Home")
		expect.equal(request.Reason.Key, "adoption")
		expect.equal(#request.Animals, 1)
		expect.equal(request.Moods[request.Animals[1].Name], "playful")
		expect.equal(request.Trips, 1)
		expect.equal(request.Pickup, "Diversion") -- nearer to Home than Remote
		expect.equal(request.Dropoff, "Home")
		expect.equal(request.Stormy, false)
		expect.equal(request.Pay, request.Reason.Base)
		expect.truthy(request.Par > 0)
	end)

	-- Fuel against load: fuel left behind is weight the plane can carry as animals.
	t.test("taking less fuel lets a plane lift more", function()
		local heavy = { Key = "heavy", Spaces = 10, Payload = 400, PilotWeight = 180, FuelWeight = 300, BurnPerPound = 0.001 }
		expect.equal(Requests.liftable(heavy, 1), 220)
		expect.equal(Requests.liftable(heavy, 0.5), 370)
		local dogs = { animal("Moose"), animal("Scout") } -- 210 lb
		expect.equal(Requests.maxFuel(cfg, dogs, heavy), 1)
		table.insert(dogs, animal("Hazel")) -- 265 lb
		expect.equal(Requests.maxFuel(cfg, dogs, heavy), 0.75)
		table.insert(dogs, animal("Biscuit"))
		table.insert(dogs, animal("Olive")) -- 355 lb
		expect.equal(Requests.maxFuel(cfg, dogs, heavy), 0.5)
		expect.equal(#Requests.trips(cfg, dogs, heavy), 1)
		table.insert(dogs, animal("Pepper")) -- 380 lb: too much even on half tanks
		expect.equal(#Requests.trips(cfg, dogs, heavy), 2)
		-- Every plane in the game can take full tanks with two big dogs aboard.
		for _, plane in cfg.Planes do
			expect.equal(Requests.maxFuel(cfg, { animal("Moose"), animal("Scout") }, plane), 1)
		end
	end)

	-- Team animals are kept for the requests that pilots share.
	t.test("a pilot's own board never offers a team animal", function()
		for seed = 1, 40 do
			for _, plane in cfg.Planes do
				for _, request in Requests.roll(cfg, Random.new(seed), "Home", nil, plane) do
					for _, a in request.Animals do
						expect.falsy(a.Team)
					end
				end
			end
		end
	end)

	-- The twin has the most room and the least lift on full tanks.
	t.test("the twin leaves fuel behind to lift a full cabin", function()
		local twin = Requests.planeNamed(cfg, "twin")
		expect.truthy(twin ~= nil)
		local cabin = { animal("Moose"), animal("Scout"), animal("Hazel"), animal("Biscuit") } -- six spaces, 315 lb
		local spaces, weight = Requests.loadOf(cabin)
		expect.equal(spaces, twin.Spaces)
		expect.truthy(weight > Requests.liftable(twin, 1))
		expect.equal(Requests.maxFuel(cfg, cabin, twin), 0.75)
		-- It still goes in one load, where the six-seat single needs two.
		expect.equal(#Requests.trips(cfg, cabin, twin), 1)
		expect.equal(#Requests.trips(cfg, cabin, Requests.planeNamed(cfg, "six")), 2)
		-- And it is the quickest of the three.
		for _, plane in cfg.Planes do
			expect.truthy(plane.CruiseSpeed <= twin.CruiseSpeed)
		end
	end)

	-- The six-seater has twice the room, and dispatch sends it bigger groups.
	t.test("the six-seater carries more in one trip", function()
		local six = Requests.planeNamed(cfg, "six")
		expect.truthy(six)
		expect.equal(Requests.planeNamed(cfg, "nonsense"), nil)
		expect.equal(#Requests.trips(cfg, { animal("Moose"), animal("Scout") }, six), 1)
		expect.equal(#Requests.trips(cfg, { animal("Moose"), animal("Scout"), animal("Pepper") }, six), 2)
		expect.truthy(Requests.loadBurn(cfg, { animal("Moose") }, six) < Requests.loadBurn(cfg, { animal("Moose") }))
	end)

	t.test("requests for the six-seater fit it, and big groups pay more", function()
		local six = Requests.planeNamed(cfg, "six")
		local liftable = six.Payload - six.PilotWeight
		local big, twoTrips, total = 0, 0, 0
		for seed = 1, 200 do
			local seen = {}
			for _, request in Requests.roll(cfg, Random.new(seed), "Home", nil, six) do
				total += 1
				expect.truthy(#request.Animals >= 1)
				expect.truthy(#request.Animals <= Requests.maxAnimals(request.Reason, six))
				expect.truthy(request.Trips <= request.Reason.MaxTrips)
				for _, load in Requests.trips(cfg, request.Animals, six) do
					local spaces, weight = Requests.loadOf(load)
					expect.truthy(spaces <= six.Spaces)
					expect.truthy(weight <= liftable)
				end
				for _, a in request.Animals do
					expect.falsy(seen[a.Name])
					seen[a.Name] = true
				end
				local extra = math.max(0, #request.Animals - request.Reason.MaxAnimals)
				expect.equal(request.Pay, request.Reason.Base + (request.Trips - 1) * cfg.ExtraTripPay + extra * cfg.ExtraAnimalPay)
				big += if extra > 0 then 1 else 0
				twoTrips += if request.Trips > 1 then 1 else 0
			end
		end
		expect.truthy(big > 0)
		-- Most of what took the four-seater two trips now takes one.
		expect.truthy(twoTrips < total * 0.15)
	end)

	t.test("the four-seater is never offered the big groups", function()
		for seed = 1, 100 do
			for _, request in Requests.roll(cfg, Random.new(seed), "Home") do
				expect.truthy(#request.Animals <= request.Reason.MaxAnimals)
			end
		end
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
