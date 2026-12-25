-- Team requests: jobs that every pilot in the server shares.
-- In Studio this lives at ServerStorage.RescueFlight.TeamJobs.
--   relay: one or two animals going further than a single hop, a leg at a time. Whoever
--     flies a leg leaves them at the next airfield for the next pilot (or for themself).
--   big: a shelter emptying out. Any pilot takes as many as their plane holds.
-- A pilot claims a load, flies it as an ordinary request, and reports back. When the
-- last animal arrives, everyone who carried one is owed the bonus.
-- Nothing here touches the game's instances: the server script owns the remotes, and
-- the tests drive this with made-up pilots and clocks.

local TeamJobs = {}
TeamJobs.__index = TeamJobs

local function shuffled(list, rng)
	local copy = table.clone(list)
	for index = #copy, 2, -1 do
		local other = rng:NextInteger(1, index)
		copy[index], copy[other] = copy[other], copy[index]
	end
	return copy
end

function TeamJobs.new(cfg, Requests, rng)
	return setmetatable({
		cfg = cfg,
		Requests = Requests,
		rng = rng,
		jobs = {}, -- open jobs, oldest first
		claims = {}, -- by pilot, the job they are flying a load of
		nextId = 1,
	}, TeamJobs)
end

function TeamJobs:animal(name)
	for _, animal in self.cfg.Animals do
		if animal.Name == name then
			return animal
		end
	end
	return nil
end

function TeamJobs:reason(key)
	for _, reason in self.cfg.Reasons do
		if reason.Key == key then
			return reason
		end
	end
	return nil
end

-- The most animals one pilot takes at once: what the logbook accepts for the reason.
function TeamJobs:mostAtOnce(reason)
	return math.max(reason.MaxAnimals, reason.BigAnimals or 0)
end

-- Opens a job of the kind, with team animals (Config.Animals) no other open job has.
function TeamJobs:add(kind)
	local cfg, rng = self.cfg, self.rng
	local taken = {}
	for _, job in self.jobs do
		for name in job.Moods do
			taken[name] = true
		end
	end
	local strips = shuffled(cfg.Strips, rng)
	local reason = self:reason(if kind == "relay" then cfg.Team.RelayReason else cfg.Team.BigReason)
	local wanted = if kind == "relay" then rng:NextInteger(1, reason.MaxAnimals) else cfg.Team.BigAnimals
	local animals = {}
	for _, animal in shuffled(cfg.Animals, rng) do
		if #animals >= wanted then
			break
		end
		if animal.Team and not taken[animal.Name] then
			table.insert(animals, animal)
			-- A relay's animals travel together, in any plane.
			if kind == "relay" and #self.Requests.trips(cfg, animals, cfg.Planes[1]) > 1 then
				table.remove(animals)
			end
		end
	end
	if #animals == 0 then
		return nil
	end
	local function apart(a, b)
		return ((a.Center - b.Center) * Vector3.new(1, 0, 1)).Magnitude
	end
	local first, last = strips[1], strips[2]
	local stops
	if kind == "relay" then
		-- The hand-over is at whichever other strip makes the longer leg shortest.
		local middle
		for index = 3, #strips do
			local strip = strips[index]
			if not middle or math.max(apart(first, strip), apart(strip, last)) < math.max(apart(first, middle), apart(middle, last)) then
				middle = strip
			end
		end
		stops = { first.Name, middle.Name, last.Name }
	else
		-- Everyone flies this one direct, so the towns are within one hop of each other.
		for index = 2, #strips do
			if apart(first, strips[index]) <= (cfg.MaxLeg or math.huge) then
				last = strips[index]
				break
			end
		end
		stops = { first.Name, last.Name }
	end
	local job = {
		Id = self.nextId,
		Kind = kind,
		Reason = reason.Key,
		Stops = stops,
		Waiting = {}, -- by leg, the names waiting where that leg starts
		Flying = {}, -- by pilot, { Leg, Names, Since }
		Delivered = {},
		Moods = {},
		Calm = {},
		Helpers = {},
		Total = #animals,
	}
	for leg = 1, #stops - 1 do
		job.Waiting[leg] = {}
	end
	for _, animal in animals do
		local scared = rng:NextNumber() < reason.ScaredChance
		job.Moods[animal.Name] = if scared then "scared" else "playful"
		job.Calm[animal.Name] = self.Requests.startCalm(job.Moods[animal.Name])
		table.insert(job.Waiting[1], animal.Name)
	end
	self.nextId += 1
	table.insert(self.jobs, job)
	return job
end

function TeamJobs:job(id)
	for _, job in self.jobs do
		if job.Id == id then
			return job
		end
	end
	return nil
end

-- Puts a pilot's load back where they took it from.
function TeamJobs:release(userId)
	local job = self.claims[userId]
	if not job then
		return
	end
	local flying = job.Flying[userId]
	for _, name in flying.Names do
		table.insert(job.Waiting[flying.Leg], name)
	end
	job.Flying[userId] = nil
	self.claims[userId] = nil
end

-- Keeps one job of each kind open, drops finished ones, and takes back loads that
-- have been out longer than any flight lasts.
function TeamJobs:refill(now)
	for userId, job in self.claims do
		if now - job.Flying[userId].Since > self.cfg.Team.ClaimSeconds then
			self:release(userId)
		end
	end
	local open = {}
	for index = #self.jobs, 1, -1 do
		if self.jobs[index].Done then
			table.remove(self.jobs, index)
		else
			open[self.jobs[index].Kind] = true
		end
	end
	for _, kind in { "relay", "big" } do
		if not open[kind] then
			self:add(kind)
		end
	end
end

-- What a pilot would carry on a leg in a plane: the first load of whoever waits there.
function TeamJobs:loadFor(job, leg, plane)
	local reason = self:reason(job.Reason)
	local animals = {}
	for _, name in job.Waiting[leg] or {} do
		table.insert(animals, self:animal(name))
	end
	if #animals == 0 then
		return {}
	end
	local load = self.Requests.trips(self.cfg, animals, plane)[1]
	while #load > self:mostAtOnce(reason) do
		table.remove(load)
	end
	return load
end

-- Hands a pilot a load from the job's leg. Returns what the client needs to fly it, or
-- nil if nobody is waiting there. A pilot flies one load at a time.
function TeamJobs:claim(userId, jobId, leg, planeKey, now)
	local job = self:job(jobId)
	if not job or job.Done or type(leg) ~= "number" or not job.Waiting[leg] then
		return nil
	end
	self:release(userId)
	local plane = self.Requests.planeNamed(self.cfg, planeKey) or self.cfg.Planes[1]
	local load = self:loadFor(job, leg, plane)
	if #load == 0 then
		return nil
	end
	local names, moods, calm = {}, {}, {}
	for _, animal in load do
		table.insert(names, animal.Name)
		moods[animal.Name] = job.Moods[animal.Name]
		calm[animal.Name] = job.Calm[animal.Name]
		table.remove(job.Waiting[leg], table.find(job.Waiting[leg], animal.Name))
	end
	job.Flying[userId] = { Leg = leg, Names = names, Since = now }
	self.claims[userId] = job
	return {
		Id = job.Id,
		Kind = job.Kind,
		Reason = job.Reason,
		Leg = leg,
		Legs = #job.Stops - 1,
		From = job.Stops[leg],
		To = job.Stops[leg + 1],
		Final = job.Stops[#job.Stops],
		Animals = names,
		Moods = moods,
		Calm = calm,
	}
end

-- A pilot reports the end of their flight. Delivered, the animals move on a leg (and
-- keep how calm they had become); otherwise they go back to where they were. A report
-- that comes sooner than any flight could be flown counts as not delivered.
-- Returns nil with no load out, else { Done, Bonus, Helpers }: Helpers are owed Bonus
-- coins each once the whole job is done.
function TeamJobs:finish(userId, delivered, calm, now)
	local job = self.claims[userId]
	if not job then
		return nil
	end
	local flying = job.Flying[userId]
	if delivered ~= true or now - flying.Since < self.cfg.Logbook.MinSecondsBetween then
		self:release(userId)
		return { Done = false, Bonus = 0, Helpers = {} }
	end
	local last = flying.Leg == #job.Stops - 1
	for _, name in flying.Names do
		local reported = type(calm) == "table" and calm[name]
		if type(reported) == "number" and reported == reported then
			job.Calm[name] = math.clamp(reported, 0, 1)
		end
		table.insert(if last then job.Delivered else job.Waiting[flying.Leg + 1], name)
	end
	job.Flying[userId] = nil
	self.claims[userId] = nil
	job.Helpers[userId] = true
	if #job.Delivered < job.Total then
		return { Done = false, Bonus = 0, Helpers = {} }
	end
	job.Done = true
	local helpers = {}
	for helper in job.Helpers do
		table.insert(helpers, helper)
	end
	table.sort(helpers)
	return { Done = true, Bonus = self.cfg.Team.Bonus, Helpers = helpers, Job = job }
end

-- The open jobs, as plain tables a client can be sent.
function TeamJobs:view()
	local list = {}
	for _, job in self.jobs do
		if not job.Done then
			local flying, loads = 0, {}
			for userId, load in job.Flying do
				flying += #load.Names
				table.insert(loads, { Pilot = userId, Leg = load.Leg, Names = table.clone(load.Names) })
			end
			table.sort(loads, function(a, b)
				return a.Pilot < b.Pilot
			end)
			local waiting = {}
			for leg, names in job.Waiting do
				waiting[leg] = table.clone(names)
			end
			table.insert(list, {
				Id = job.Id,
				Kind = job.Kind,
				Reason = job.Reason,
				Stops = table.clone(job.Stops),
				Waiting = waiting,
				Flying = flying,
				Loads = loads, -- who has which animals in the air, and on which leg
				Delivered = #job.Delivered,
				Total = job.Total,
				Moods = table.clone(job.Moods),
				Calm = table.clone(job.Calm),
				Bonus = self.cfg.Team.Bonus,
			})
		end
	end
	return list
end

return TeamJobs
