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

	-- A logbook with exactly what the rating with this key asks for.
	local function bookFor(key)
		local rating = Ratings.named(cfg, key)
		local book = Logbook.new()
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
		expect.equal(Ratings.of(cfg, Logbook.new()).Key, "student")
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
		local book = Logbook.new()
		book.Flights, book.Animals, book.Relaxed = 500, 500, 0
		local held = Ratings.of(cfg, book)
		local wanted = Ratings.next(cfg, book)
		expect.truthy((wanted.Relaxed or 0) > 0)
		expect.falsy(Ratings.holds(cfg, book, "multi"))
		expect.truthy(held.Key ~= "multi")
	end)

	t.test("the next rating says how far along the pilot is", function()
		local book = Logbook.new()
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
		expect.equal(Ratings.allowedFor(cfg, Logbook.new()).MaxLeg, cfg.ShortLeg)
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
		local book = Logbook.new()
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

	t.test("a plane that needs a rating cannot be bought without it", function()
		local twin = Requests.planeNamed(cfg, "twin")
		expect.truthy(twin.Rating ~= nil)
		local book = Logbook.new()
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
		expect.truthy(Ratings.mayFly(cfg, Logbook.new(), Requests.planeNamed(cfg, "six")))
	end)
end
