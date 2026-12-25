-- Tests for ServerStorage.RescueFlight.TeamJobs.
-- In Studio this lives at ServerStorage.UnitTest.Cases.TeamJobs_Test and is run by
-- ServerStorage.UnitTest.RunUnitTest during a playtest (see tests/RunUnitTest.luau).
-- Covers the jobs pilots share: relays handed on leg by leg, big jobs split between
-- planes, loads given back, and the bonus for everyone who helped.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local cfg = require(ReplicatedStorage.RescueFlight.Config)
	local Requests = require(ReplicatedStorage.RescueFlight.Requests)
	local Logbook = require(ReplicatedStorage.RescueFlight.Logbook)
	local TeamJobs = require(ServerStorage.RescueFlight.TeamJobs)
	local expect = t.expect

	local function board(seed)
		local jobs = TeamJobs.new(cfg, Requests, Random.new(seed or 7))
		jobs:refill(0)
		return jobs
	end
	local function jobOf(jobs, kind)
		for _, job in jobs:view() do
			if job.Kind == kind then
				return job
			end
		end
		return nil
	end

	t.test("keeps one relay and one big job open, with different animals", function()
		for seed = 1, 20 do
			local jobs = board(seed)
			local relay, big = jobOf(jobs, "relay"), jobOf(jobs, "big")
			expect.equal(#jobs:view(), 2)
			expect.equal(#relay.Stops, 3)
			expect.equal(#big.Stops, 2)
			-- No leg of either is longer than one pilot is asked to fly.
			for _, job in { relay, big } do
				for leg = 1, #job.Stops - 1 do
					local from, to = Requests.stripNamed(cfg, job.Stops[leg]), Requests.stripNamed(cfg, job.Stops[leg + 1])
					expect.truthy(((from.Center - to.Center) * Vector3.new(1, 0, 1)).Magnitude <= cfg.MaxLeg)
				end
			end
			expect.equal(#big.Waiting[1], cfg.Team.BigAnimals)
			expect.truthy(#relay.Waiting[1] >= 1)
			for _, name in relay.Waiting[1] do
				expect.falsy(table.find(big.Waiting[1], name))
			end
			-- A relay's animals fit the smallest plane in one load.
			local animals = {}
			for _, name in relay.Waiting[1] do
				table.insert(animals, jobs:animal(name))
			end
			expect.equal(#Requests.trips(cfg, animals, cfg.Planes[1]), 1)
		end
	end)

	t.test("a relay is handed on leg by leg and pays everyone who flew one", function()
		local jobs = board()
		local relay = jobOf(jobs, "relay")
		local count = #relay.Waiting[1]
		local first = jobs:claim(101, relay.Id, 1, "four", 0)
		expect.equal(first.From, relay.Stops[1])
		expect.equal(first.To, relay.Stops[2])
		expect.equal(first.Final, relay.Stops[3])
		expect.equal(#first.Animals, count)
		-- Nobody is waiting for the second leg yet, and the first is taken.
		expect.falsy(jobs:claim(102, relay.Id, 2, "four", 5))
		expect.falsy(jobs:claim(102, relay.Id, 1, "four", 5))
		local calm = {}
		for _, name in first.Animals do
			calm[name] = 0.8
		end
		local result = jobs:finish(101, true, calm, 100)
		expect.equal(result.Done, false)
		expect.equal(#jobOf(jobs, "relay").Waiting[2], count)
		-- The next pilot finds them as calm as the first left them.
		local second = jobs:claim(102, relay.Id, 2, "six", 110)
		expect.equal(second.From, relay.Stops[2])
		expect.equal(second.To, relay.Stops[3])
		expect.equal(second.Calm[second.Animals[1]], 0.8)
		result = jobs:finish(102, true, calm, 220)
		expect.equal(result.Done, true)
		expect.equal(result.Bonus, cfg.Team.Bonus)
		expect.equal(#result.Helpers, 2)
		expect.equal(result.Helpers[1], 101)
		expect.equal(result.Helpers[2], 102)
		-- A finished job leaves the board, and a new relay takes its place.
		jobs:refill(230)
		expect.truthy(jobOf(jobs, "relay").Id ~= relay.Id)
	end)

	t.test("one pilot alone can fly a whole relay", function()
		local jobs = board()
		local relay = jobOf(jobs, "relay")
		jobs:claim(101, relay.Id, 1, "four", 0)
		jobs:finish(101, true, {}, 60)
		expect.truthy(jobs:claim(101, relay.Id, 2, "four", 70))
		local result = jobs:finish(101, true, {}, 140)
		expect.equal(result.Done, true)
		expect.equal(#result.Helpers, 1)
	end)

	t.test("a big job is split between planes by what each can carry", function()
		local jobs = board()
		local big = jobOf(jobs, "big")
		local reason = jobs:reason(big.Reason)
		local carried, trips = 0, 0
		local now = 0
		while carried < big.Total do
			trips += 1
			local pilot = 200 + trips % 2
			local key = if pilot == 200 then "four" else "six"
			local load = jobs:claim(pilot, big.Id, 1, key, now)
			expect.truthy(load ~= nil)
			local animals = {}
			for _, name in load.Animals do
				table.insert(animals, jobs:animal(name))
			end
			-- Each load fits the plane, and is one the logbook will accept.
			expect.equal(#Requests.trips(cfg, animals, Requests.planeNamed(cfg, key)), 1)
			expect.truthy(#load.Animals <= Logbook.maxAnimals(reason))
			carried += #load.Animals
			now += 60
			local result = jobs:finish(pilot, true, {}, now)
			expect.equal(result.Done, carried == big.Total)
			if result.Done then
				expect.equal(#result.Helpers, 2)
			end
			expect.truthy(trips < 10)
		end
		expect.truthy(trips >= 2)
	end)

	t.test("a load that does not arrive goes back to wait", function()
		local jobs = board()
		local big = jobOf(jobs, "big")
		local load = jobs:claim(101, big.Id, 1, "four", 0)
		expect.equal(#jobOf(jobs, "big").Waiting[1], big.Total - #load.Animals)
		expect.equal(jobOf(jobs, "big").Flying, #load.Animals)
		-- Out of fuel.
		jobs:finish(101, false, {}, 90)
		expect.equal(#jobOf(jobs, "big").Waiting[1], big.Total)
		-- The pilot leaves the game.
		jobs:claim(101, big.Id, 1, "four", 100)
		jobs:release(101)
		expect.equal(#jobOf(jobs, "big").Waiting[1], big.Total)
		-- The pilot never reports back.
		jobs:claim(101, big.Id, 1, "four", 200)
		jobs:refill(200 + cfg.Team.ClaimSeconds + 1)
		expect.equal(#jobOf(jobs, "big").Waiting[1], big.Total)
		-- Taking a second load gives the first one back.
		jobs:claim(101, big.Id, 1, "four", 2000)
		jobs:claim(101, jobOf(jobs, "relay").Id, 1, "four", 2001)
		expect.equal(#jobOf(jobs, "big").Waiting[1], big.Total)
	end)

	t.test("the view says who is carrying what", function()
		local jobs = board()
		local big = jobOf(jobs, "big")
		expect.equal(#big.Loads, 0)
		local first = jobs:claim(101, big.Id, 1, "four", 100)
		local second = jobs:claim(55, big.Id, 1, "four", 100)
		local loads = jobOf(jobs, "big").Loads
		expect.equal(#loads, 2)
		expect.equal(loads[1].Pilot, 55)
		expect.equal(loads[2].Pilot, 101)
		expect.equal(loads[1].Leg, 1)
		expect.equal(table.concat(loads[1].Names, ","), table.concat(second.Animals, ","))
		expect.equal(table.concat(loads[2].Names, ","), table.concat(first.Animals, ","))
		jobs:finish(55, true, {}, 400)
		expect.equal(#jobOf(jobs, "big").Loads, 1)
	end)

	t.test("refuses reports that could not be true", function()
		local jobs = board()
		local big = jobOf(jobs, "big")
		-- No load out.
		expect.falsy(jobs:finish(101, true, {}, 50))
		-- Delivered sooner than a flight can be flown: the animals go back.
		jobs:claim(101, big.Id, 1, "four", 100)
		local result = jobs:finish(101, true, {}, 101)
		expect.equal(result.Done, false)
		expect.equal(#jobOf(jobs, "big").Waiting[1], big.Total)
		expect.equal(jobOf(jobs, "big").Delivered, 0)
		-- Jobs and legs that do not exist.
		expect.falsy(jobs:claim(101, 999, 1, "four", 200))
		expect.falsy(jobs:claim(101, big.Id, 2, "four", 200))
		expect.falsy(jobs:claim(101, big.Id, "1", "four", 200))
		-- A made-up plane is flown as the first plane.
		local load = jobs:claim(101, big.Id, 1, "rocket", 200)
		local animals = {}
		for _, name in load.Animals do
			table.insert(animals, jobs:animal(name))
		end
		expect.equal(#Requests.trips(cfg, animals, cfg.Planes[1]), 1)
		-- Calm that is not a number between 0 and 1 is not taken.
		local name = load.Animals[1]
		local before = jobOf(jobs, "big").Calm[name]
		jobs:finish(101, true, { [name] = 0 / 0 }, 300)
		expect.equal(jobOf(jobs, "big").Calm[name], before)
	end)
end
