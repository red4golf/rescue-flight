-- Tests for ReplicatedStorage.RescueFlight.Ratings, and for what a rating opens in
-- Requests and Logbook. In Studio this lives at ServerStorage.UnitTest.Cases.Ratings_Test
-- and is run by ServerStorage.UnitTest.RunUnitTest during a playtest.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local cfg = require(ReplicatedStorage.RescueFlight.Config)
	local Ratings = require(ReplicatedStorage.RescueFlight.Ratings)
	local Requests = require(ReplicatedStorage.RescueFlight.Requests)
	local Logbook = require(ReplicatedStorage.RescueFlight.Logbook)
	local FM = require(ReplicatedStorage.RescueFlight.FlightModel)
	local expect = t.expect

	-- A new logbook with every checkride passed, so that totals alone decide the rating.
	local function seasoned()
		local book = Logbook.new()
		book.Checkrides = #cfg.Ratings - 1
		return book
	end

	-- A logbook with exactly what the rating with this key asks for.
	local function bookFor(key)
		local rating = Ratings.named(cfg, key)
		local book = seasoned()
		book.Flights = rating.Flights or 0
		book.Animals = math.max(rating.Animals or 0, rating.Relaxed or 0)
		book.Relaxed = rating.Relaxed or 0
		return book
	end

	local function legOf(request)
		local a = Requests.stripNamed(cfg, request.Pickup).Center
		local b = Requests.stripNamed(cfg, request.Dropoff).Center
		return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
	end

	t.test("a new pilot is a student, and the ladder only climbs", function()
		expect.equal(Ratings.of(cfg, seasoned()).Key, "student")
		expect.equal(Ratings.of(cfg, nil).Key, "student")
		local last = { Flights = 0, Animals = 0, Relaxed = 0 }
		for index, rating in cfg.Ratings do
			for key, least in last do
				expect.truthy((rating[key] or 0) >= least or rating[key] == nil)
				last[key] = math.max(least, rating[key] or 0)
			end
			expect.truthy(type(rating.Name) == "string" and type(rating.Opens) == "string")
			local _, at = Ratings.named(cfg, rating.Key)
			expect.equal(at, index)
		end
	end)

	t.test("a rating is earned when the logbook shows what it asks for", function()
		for index, rating in cfg.Ratings do
			local book = bookFor(rating.Key)
			-- Totals a later rating asks for count too: fill in every earlier need.
			for at = 1, index do
				local earlier = cfg.Ratings[at]
				book.Flights = math.max(book.Flights, earlier.Flights or 0)
				book.Animals = math.max(book.Animals, earlier.Animals or 0, earlier.Relaxed or 0)
				book.Relaxed = math.max(book.Relaxed, earlier.Relaxed or 0)
			end
			expect.equal(Ratings.of(cfg, book).Key, rating.Key)
			expect.truthy(Ratings.holds(cfg, book, rating.Key))
			if index > 1 then
				book.Flights -= 1
				expect.falsy(Ratings.holds(cfg, book, rating.Key))
			end
		end
	end)

	t.test("flights alone do not earn a rating that asks for relaxed arrivals", function()
		local book = seasoned()
		book.Flights, book.Animals, book.Relaxed = 500, 500, 0
		local held = Ratings.of(cfg, book)
		local wanted = Ratings.next(cfg, book)
		expect.truthy((wanted.Relaxed or 0) > 0)
		expect.falsy(Ratings.holds(cfg, book, "multi"))
		expect.truthy(held.Key ~= "multi")
	end)

	t.test("the next rating says how far along the pilot is", function()
		local book = seasoned()
		book.Flights = 5
		book.Animals, book.Relaxed = 9, 2
		expect.equal(Ratings.of(cfg, book).Key, "private")
		local wanted, progress = Ratings.next(cfg, book)
		expect.equal(wanted.Key, "instrument")
		expect.equal(Ratings.progressWords(progress), string.format("5 of %d flights, 2 of %d relaxed arrivals", wanted.Flights, wanted.Relaxed))
		-- Progress never reads past what is asked for.
		book.Flights = 500
		local _, capped = Ratings.next(cfg, book)
		expect.equal(capped[1].have, capped[1].need)
		-- At the top there is nothing next.
		book.Animals, book.Relaxed = 500, 500
		expect.equal(Ratings.next(cfg, book), nil)
	end)

	t.test("each rating keeps what the ones below it opened", function()
		local student = Ratings.allowed(cfg, 1)
		expect.truthy(student.Reasons.adoption and student.Reasons.overcrowded)
		expect.falsy(student.Reasons.medical or student.Reasons.disaster)
		expect.equal(student.MaxLeg, cfg.ShortLeg)
		expect.falsy(student.Night or student.Storms or student.BigLoads)
		local top = Ratings.allowed(cfg, #cfg.Ratings)
		for _, reason in cfg.Reasons do
			expect.truthy(top.Reasons[reason.Key])
		end
		expect.equal(top.MaxLeg, cfg.MaxLeg)
		expect.truthy(top.Night and top.Storms and top.BigLoads)
		local _, private = Ratings.named(cfg, "private")
		local mid = Ratings.allowed(cfg, private)
		expect.truthy(mid.Night and mid.Reasons.medical and mid.Reasons.adoption)
		expect.falsy(mid.Storms)
		expect.equal(Ratings.allowedFor(cfg, seasoned()).MaxLeg, cfg.ShortLeg)
	end)

	t.test("a student's board has short hops, clear of the storm, for the reasons opened", function()
		local allowed = Ratings.allowed(cfg, 1)
		for seed = 1, 60 do
			local rng = Random.new(seed)
			local weather = FM.rollWeather(cfg, rng)
			local requests = Requests.roll(cfg, rng, "Home", weather, nil, allowed)
			expect.truthy(#requests >= 1)
			for _, request in requests do
				expect.truthy(allowed.Reasons[request.Reason.Key])
				expect.truthy(legOf(request) <= cfg.ShortLeg)
				expect.falsy(request.Stormy)
			end
		end
	end)

	t.test("a student parked anywhere is still offered something", function()
		local allowed = Ratings.allowed(cfg, 1)
		for _, strip in cfg.Strips do
			for seed = 1, 10 do
				local rng = Random.new(seed)
				local weather = FM.rollWeather(cfg, rng)
				expect.truthy(#Requests.roll(cfg, rng, strip.Name, weather, nil, allowed) >= 1)
			end
		end
	end)

	t.test("the larger groups wait for the rating that opens them", function()
		local six = Requests.planeNamed(cfg, "six")
		local _, instrument = Ratings.named(cfg, "instrument")
		local before, after = Ratings.allowed(cfg, instrument), Ratings.allowed(cfg, #cfg.Ratings)
		local sawBig = false
		for seed = 1, 80 do
			for _, request in Requests.roll(cfg, Random.new(seed), "Home", nil, six, before) do
				expect.truthy(#request.Animals <= request.Reason.MaxAnimals)
			end
			for _, request in Requests.roll(cfg, Random.new(seed), "Home", nil, six, after) do
				sawBig = sawBig or #request.Animals > request.Reason.MaxAnimals
			end
		end
		expect.truthy(sawBig)
	end)

	t.test("with every rating the board is the one dealt without ratings", function()
		local top = Ratings.allowed(cfg, #cfg.Ratings)
		for seed = 1, 20 do
			local a = Requests.roll(cfg, Random.new(seed), "Home")
			local b = Requests.roll(cfg, Random.new(seed), "Home", nil, nil, top)
			expect.equal(#a, #b)
			for index, request in a do
				expect.equal(request.Pickup, b[index].Pickup)
				expect.equal(request.Dropoff, b[index].Dropoff)
				expect.equal(request.Reason.Key, b[index].Reason.Key)
			end
		end
	end)

	t.test("what is left to do for the next rating is put in words", function()
		local book = seasoned()
		book.Flights, book.Animals, book.Relaxed = 7, 12, 3
		local wanted, progress = Ratings.next(cfg, book)
		expect.equal(wanted.Key, "instrument")
		expect.equal(Ratings.remainingWords(progress), string.format("1 more flight and %d more relaxed arrivals", wanted.Relaxed - 3))
		book.Relaxed = wanted.Relaxed
		local _, nearly = Ratings.next(cfg, book)
		expect.equal(Ratings.remainingWords(nearly), "1 more flight")
	end)

	t.test("a shared request is only offered if the rating opens it", function()
		local student = Ratings.allowed(cfg, 1)
		local reason
		for _, candidate in cfg.Reasons do
			if candidate.Key == cfg.Team.RelayReason then
				reason = candidate
			end
		end
		local function request(from, to, stormy)
			return { Reason = reason, Pickup = from, Dropoff = to, Stormy = stormy }
		end
		-- With no rating given, anything goes.
		expect.truthy(Requests.permits(cfg, request("Home", "Remote", true), nil))
		-- A short clear hop is open to a student; the same hop through the storm is not.
		expect.truthy(Requests.permits(cfg, request("Seal", "Home", false), student))
		expect.falsy(Requests.permits(cfg, request("Seal", "Home", true), student))
		-- Nor is a hop longer than a student's routes.
		expect.falsy(Requests.permits(cfg, request("Home", "Remote", false), student))
		-- Nor a reason not yet opened.
		local vet = request("Seal", "Home", false)
		for _, candidate in cfg.Reasons do
			if candidate.Key == "medical" then
				vet.Reason = candidate
			end
		end
		expect.falsy(Requests.permits(cfg, vet, student))
		-- With every rating, all of them are.
		local top = Ratings.allowed(cfg, #cfg.Ratings)
		expect.truthy(Requests.permits(cfg, request("Home", "Remote", true), top))
		expect.truthy(Requests.permits(cfg, vet, top))
	end)

	-- A flight report, as a client sends it.
	local function flight(checkride, delivered, time)
		return {
			Reason = "adoption",
			From = "Home",
			To = "Seal",
			Delivered = delivered,
			Seconds = 60,
			Payout = 50,
			Time = time,
			Checkride = checkride,
			Animals = { { Name = cfg.Animals[1].Name, Mood = "playful", Calm = 1 } },
		}
	end

	t.test("every rating above the first has a checkride", function()
		for index, rating in cfg.Ratings do
			expect.equal(rating.Checkride ~= nil, index > 1)
			if rating.Checkride then
				expect.truthy(type(rating.Checkride.Task) == "string")
				expect.truthy(Logbook.reasonNamed(cfg, rating.Checkride.Reason) ~= nil)
			end
		end
	end)

	t.test("the totals alone do not give a rating: its checkride comes due", function()
		local book = bookFor("private")
		book.Checkrides = 0
		expect.equal(Ratings.of(cfg, book).Key, "student")
		expect.equal(Ratings.checkride(cfg, book).Key, "private")
		-- Not before the totals are there, and not once every rating is held.
		book.Flights -= 1
		expect.equal(Ratings.checkride(cfg, book), nil)
		local top = bookFor("multi")
		for _, rating in cfg.Ratings do
			top.Flights = math.max(top.Flights, rating.Flights or 0)
			top.Animals = math.max(top.Animals, rating.Animals or 0, rating.Relaxed or 0)
			top.Relaxed = math.max(top.Relaxed, rating.Relaxed or 0)
		end
		expect.equal(Ratings.of(cfg, top).Key, "multi")
		expect.equal(Ratings.checkride(cfg, top), nil)
		-- With the totals for everything, the checkrides still come one at a time.
		top.Checkrides = 1
		expect.equal(Ratings.of(cfg, top).Key, "private")
		expect.equal(Ratings.checkride(cfg, top).Key, "instrument")
	end)

	t.test("a checkride flown and delivered earns the rating, and only then", function()
		local book = bookFor("private")
		book.Checkrides = 0
		-- An ordinary flight earns nothing, however many there are.
		expect.equal(Logbook.record(cfg, book, flight(nil, true, "night"), 100).Checkride, nil)
		expect.equal(Ratings.of(cfg, book).Key, "student")
		-- Nor does the checkride if the animals did not arrive, or it was flown by day.
		expect.equal(Logbook.record(cfg, book, flight("private", false, "night"), 200).Checkride, nil)
		expect.equal(Logbook.record(cfg, book, flight("private", true, "day"), 300).Checkride, nil)
		-- Nor one for a rating that is not the one due.
		expect.equal(Logbook.record(cfg, book, flight("multi", true, "night"), 400).Checkride, nil)
		expect.equal(Logbook.record(cfg, book, flight("nonsense", true, "night"), 500).Checkride, nil)
		expect.equal(book.Checkrides, 0)
		-- Delivered after dark, it does, and the flight is marked in the logbook.
		local entry = Logbook.record(cfg, book, flight("private", true, "night"), 600)
		expect.equal(entry.Checkride, "private")
		expect.equal(book.Checkrides, 1)
		expect.equal(Ratings.of(cfg, book).Key, "private")
		expect.truthy(string.find(Logbook.describe(cfg, entry).detail, "Checkride passed: Private Pilot", 1, true) ~= nil)
		-- It cannot be passed twice.
		expect.equal(Logbook.record(cfg, book, flight("private", true, "night"), 700).Checkride, nil)
		expect.equal(book.Checkrides, 1)
	end)

	t.test("checkrides passed survive storage, held to the ladder", function()
		local book = bookFor("private")
		book.Checkrides = 1
		expect.equal(Logbook.clean(cfg, book).Checkrides, 1)
		book.Checkrides = 99
		expect.equal(Logbook.clean(cfg, book).Checkrides, #cfg.Ratings - 1)
		book.Checkrides = "all of them"
		expect.equal(Logbook.clean(cfg, book).Checkrides, 0)
		-- A logbook saved before there were checkrides has none.
		book.Checkrides = nil
		expect.equal(Ratings.of(cfg, Logbook.clean(cfg, book)).Key, "student")
	end)

	t.test("a checkride request is what its rating sets", function()
		for seed = 1, 12 do
			local weather = FM.rollWeather(cfg, Random.new(seed))
			for _, rating in cfg.Ratings do
				local ride = rating.Checkride
				if ride then
					for _, strip in cfg.Strips do
						local request = Requests.checkride(cfg, Random.new(seed), rating, strip.Name, cfg.Planes[1], weather)
						expect.equal(request.Checkride.Key, rating.Key)
						expect.equal(request.Checkride.Night, ride.Night == true)
						expect.equal(request.Reason.Key, ride.Reason)
						expect.truthy(#request.Animals >= 1 and #request.Animals <= ride.Animals)
						expect.truthy(request.Trips <= request.Reason.MaxTrips)
						expect.truthy(request.Pickup ~= strip.Name and request.Pickup ~= request.Dropoff)
						expect.truthy(legOf(request) <= cfg.MaxLeg)
						for _, animal in request.Animals do
							expect.equal(request.Moods[animal.Name], if ride.Scared then "scared" else "playful")
						end
						-- It leaves alone the animals of requests already on the board.
						local board = Requests.roll(cfg, Random.new(seed), strip.Name, weather, cfg.Planes[1], nil)
						local beside = Requests.checkride(cfg, Random.new(seed), rating, strip.Name, cfg.Planes[1], weather, board)
						for _, other in board do
							for _, animal in other.Animals do
								expect.equal(table.find(beside.Animals, animal), nil)
							end
						end
						-- Its words name the rating.
						expect.truthy(string.find(Requests.describe(cfg, request).why, rating.Name, 1, true) ~= nil)
						-- Where some hop from here runs through the storm with the animals
						-- aboard, a storm checkride takes one, and where some route stays
						-- clear, any other checkride does.
						local stormLeg, clearRoute = false, false
						for _, pickup in cfg.Strips do
							for _, dropoff in cfg.Strips do
								local a, b = pickup.Center, dropoff.Center
								local leg = math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
								if pickup.Name ~= strip.Name and dropoff.Name ~= pickup.Name and leg <= cfg.MaxLeg then
									local loaded = Requests.crossesStorm(weather, a, b)
									stormLeg = stormLeg or loaded
									clearRoute = clearRoute or not (loaded or Requests.crossesStorm(weather, strip.Center, a))
								end
							end
						end
						if ride.Storm and stormLeg then
							local a = Requests.stripNamed(cfg, request.Pickup).Center
							local b = Requests.stripNamed(cfg, request.Dropoff).Center
							expect.truthy(Requests.crossesStorm(weather, a, b))
						elseif not ride.Storm and clearRoute then
							expect.falsy(request.Stormy)
						end
					end
				end
			end
		end
	end)

	t.test("a plane that needs a rating cannot be bought without it", function()
		local twin = Requests.planeNamed(cfg, "twin")
		expect.truthy(twin.Rating ~= nil)
		local book = seasoned()
		book.Coins = twin.Price + 100
		local ok, why = Logbook.buy(cfg, book, "twin")
		expect.falsy(ok)
		expect.equal(why, "Needs the " .. Ratings.named(cfg, twin.Rating).Name .. ".")
		expect.equal(book.Coins, twin.Price + 100)
		local may, wants = Ratings.mayFly(cfg, book, twin)
		expect.falsy(may)
		expect.equal(wants.Key, twin.Rating)

		local rated = bookFor(twin.Rating)
		rated.Flights, rated.Animals, rated.Relaxed = 100, 200, 100
		rated.Coins = twin.Price
		expect.truthy(Logbook.buy(cfg, rated, "twin"))
		expect.equal(rated.Plane, "twin")
		-- A plane with no rating asked is open to anyone.
		expect.truthy(Ratings.mayFly(cfg, seasoned(), Requests.planeNamed(cfg, "six")))
	end)
end
