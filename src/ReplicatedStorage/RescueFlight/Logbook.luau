-- The pilot's logbook: every flight flown and every animal carried, and the coins
-- earned. Pure rules: no instances, no storage. Anything that comes from a client or
-- out of storage goes through clean() or cleanEntry() before it is trusted.

local Requests = require(script.Parent.Requests)
local Ratings = require(script.Parent.Ratings)

local Logbook = {}

-- The pilot's rating is read from the logbook: see Ratings.
Logbook.Ratings = Ratings

Logbook.Version = 1

function Logbook.new()
	return { Version = Logbook.Version, Coins = 0, Flights = 0, Night = 0, Animals = 0, Relaxed = 0, Checkrides = 0, Entries = {}, Plane = "four", Planes = { "four" } }
end

local function reasonNamed(cfg, key)
	for _, reason in cfg.Reasons do
		if reason.Key == key then
			return reason
		end
	end
	return nil
end
Logbook.reasonNamed = reasonNamed

local function animalNamed(cfg, name)
	for _, animal in cfg.Animals do
		if animal.Name == name then
			return animal
		end
	end
	return nil
end

-- The time of day a flight was flown at, from cfg.Daylight.Times; day if not known.
local function timeNamed(cfg, key)
	for _, time in cfg.Daylight.Times do
		if time.Key == key then
			return time
		end
	end
	return cfg.Daylight.Times[1]
end

local function wholeNumber(value, low, high)
	if type(value) ~= "number" or value ~= value then
		return low
	end
	return math.clamp(math.floor(value), low, high)
end

-- The most animals any plane is asked to carry for this reason.
function Logbook.maxAnimals(reason)
	return math.max(reason.MaxAnimals, reason.BigAnimals or 0)
end

-- The most a request for this reason can pay, in any plane, with every bonus and
-- nothing taken off.
function Logbook.maxPayout(cfg, reason)
	local most = Logbook.maxAnimals(reason)
	return reason.Base
		+ (reason.MaxTrips - 1) * cfg.ExtraTripPay
		+ (most - reason.MaxAnimals) * cfg.ExtraAnimalPay
		+ reason.BonusMax
		+ most * cfg.Temperament.CareBonus
end

-- Buys a plane with the logbook's coins and makes it the one flown. A plane with a
-- Rating needs the pilot to hold it. Returns true, or false and why not.
function Logbook.buy(cfg, book, key)
	local plane = type(key) == "string" and Requests.planeNamed(cfg, key)
	if not plane then
		return false, "There is no such plane."
	elseif table.find(book.Planes, plane.Key) then
		return false, "You already own it."
	end
	local may, rating = Ratings.mayFly(cfg, book, plane)
	if not may then
		return false, string.format("Needs the %s.", rating.Name)
	elseif book.Coins < plane.Price then
		return false, string.format("%d more coins needed.", plane.Price - book.Coins)
	end
	book.Coins -= plane.Price
	table.insert(book.Planes, plane.Key)
	book.Plane = plane.Key
	return true
end

-- Makes a plane the pilot owns the one flown. Returns whether it did.
function Logbook.choose(cfg, book, key)
	if type(key) ~= "string" or not table.find(book.Planes, key) or not Requests.planeNamed(cfg, key) then
		return false
	end
	book.Plane = key
	return true
end

-- Builds the entry for a finished flight. `outcomes` lists the animals carried, each
-- { Name, Mood, Calm, Sick }. `delivered` is false when the plane ran dry and put
-- down somewhere else with them aboard. `time` is the time of day it was flown at:
-- a Key from cfg.Daylight.Times.
function Logbook.entry(request, toStrip, delivered, seconds, payout, outcomes, time)
	local animals = {}
	for _, outcome in outcomes do
		table.insert(animals, { Name = outcome.Name, Mood = outcome.Mood, Calm = outcome.Calm, Sick = outcome.Sick == true })
	end
	return {
		Reason = request.Reason.Key,
		From = request.Pickup,
		To = toStrip,
		Delivered = delivered,
		Seconds = seconds,
		Payout = payout,
		Time = time,
		Animals = animals,
	}
end

-- Returns a safe copy of an entry, or nil if it is not one. Names must be ones the
-- game knows, and numbers are held to what a flight could really produce, so a
-- tampered client cannot write arbitrary text or award itself a fortune.
function Logbook.cleanEntry(cfg, raw)
	if type(raw) ~= "table" then
		return nil
	end
	local reason = reasonNamed(cfg, raw.Reason)
	local from = type(raw.From) == "string" and Requests.stripNamed(cfg, raw.From)
	local to = type(raw.To) == "string" and Requests.stripNamed(cfg, raw.To)
	if not reason or not from or not to or type(raw.Animals) ~= "table" then
		return nil
	end
	local animals, seen = {}, {}
	for index, rawAnimal in raw.Animals do
		if type(index) ~= "number" or #animals >= Logbook.maxAnimals(reason) then
			break
		end
		local animal = type(rawAnimal) == "table" and type(rawAnimal.Name) == "string" and animalNamed(cfg, rawAnimal.Name)
		if animal and not seen[animal.Name] then
			seen[animal.Name] = true
			local calm = if type(rawAnimal.Calm) == "number" and rawAnimal.Calm == rawAnimal.Calm then math.clamp(rawAnimal.Calm, 0, 1) else 0
			table.insert(animals, {
				Name = animal.Name,
				Mood = if rawAnimal.Mood == "scared" then "scared" else "playful",
				Calm = math.floor(calm * 100 + 0.5) / 100,
				Sick = rawAnimal.Sick == true,
			})
		end
	end
	local delivered = raw.Delivered == true
	local most = if delivered then Logbook.maxPayout(cfg, reason) elseif #animals > 0 then cfg.FuelOutPayoutWithCargo else cfg.FuelOutPayoutEmpty
	return {
		Reason = reason.Key,
		From = from.Name,
		To = to.Name,
		Delivered = delivered,
		Seconds = wholeNumber(raw.Seconds, 0, 3600),
		Payout = wholeNumber(raw.Payout, 0, most),
		When = wholeNumber(raw.When, 0, 4102444800),
		Heard = raw.Heard == true,
		Time = timeNamed(cfg, raw.Time).Key,
		-- The rating this flight was the checkride for, if it was one.
		Checkride = if type(raw.Checkride) == "string" and Ratings.named(cfg, raw.Checkride) then raw.Checkride else nil,
		Animals = animals,
	}
end

-- News arrives about earlier flights: each entry not yet heard from that is at least
-- cfg.Logbook.NewsAfterFlights flights old (or, with `all`, every one, as when the
-- pilot comes back another day) is marked as heard from. Returns the When stamps of
-- the entries that news has just arrived for.
function Logbook.hear(cfg, book, all)
	local fresh = {}
	for index, entry in book.Entries do
		if not entry.Heard and (all or index > cfg.Logbook.NewsAfterFlights) then
			entry.Heard = true
			table.insert(fresh, entry.When)
		end
	end
	return fresh
end

-- What became of one animal, in words. The same animal on the same flight always
-- gets the same news.
local NEWS = {
	adoption = {
		"{name} is home with the family in {town}, and has claimed the sofa.",
		"{name} went home with the family in {town}. They sent a photo from the garden.",
		"{name} has settled in with the family in {town} and follows them everywhere.",
	},
	medical = {
		"{name} came through treatment at the clinic in {town} and is getting stronger.",
		"The vet in {town} says {name} is on the mend and eating well.",
		"{name} is recovering in {town}, and is up and about again.",
	},
	disaster = {
		"{name} is safe and dry in {town} until the water goes down.",
		"{name} is being fostered in {town}, and is sleeping through the night again.",
		"The flood has passed. {name} is safe in {town}, waiting to go home.",
	},
	overcrowded = {
		"{name} was adopted from {town} Rescue this week.",
		"{name} has room to stretch out at {town} Rescue, and visitors are asking.",
		"A foster family from {town} Rescue has taken {name} in.",
	},
}
function Logbook.news(cfg, entry, logged)
	local line
	if entry.Delivered then
		local lines = NEWS[entry.Reason]
		-- Animals on the same flight get different lines where there are enough to go round.
		line = lines[(entry.When + (table.find(entry.Animals, logged) or 1)) % #lines + 1]
	else
		line = "Another pilot flew {name} on from {town} the next morning."
	end
	local words = { name = logged.Name, town = Requests.stripNamed(cfg, entry.To).Town }
	return (string.gsub(line, "{(%a+)}", words))
end

-- Returns a safe logbook from whatever came out of storage; nil or nonsense gives a new one.
function Logbook.clean(cfg, raw)
	local book = Logbook.new()
	if type(raw) ~= "table" then
		return book
	end
	book.Coins = wholeNumber(raw.Coins, 0, 1e9)
	book.Flights = wholeNumber(raw.Flights, 0, 1e7)
	book.Night = wholeNumber(raw.Night, 0, book.Flights)
	book.Animals = wholeNumber(raw.Animals, 0, 1e7)
	book.Relaxed = wholeNumber(raw.Relaxed, 0, book.Animals)
	book.Checkrides = wholeNumber(raw.Checkrides, 0, #cfg.Ratings - 1)
	-- Planes: only ones the game knows, each once; the starter plane is always owned.
	if type(raw.Planes) == "table" then
		for index, key in raw.Planes do
			if type(index) == "number" and type(key) == "string" and Requests.planeNamed(cfg, key) and not table.find(book.Planes, key) then
				table.insert(book.Planes, key)
			end
		end
	end
	Logbook.choose(cfg, book, raw.Plane)
	if type(raw.Entries) == "table" then
		for index, rawEntry in raw.Entries do
			if type(index) ~= "number" or #book.Entries >= cfg.Logbook.MaxEntries then
				break
			end
			local entry = Logbook.cleanEntry(cfg, rawEntry)
			if entry and #entry.Animals > 0 then
				table.insert(book.Entries, entry)
			end
		end
	end
	return book
end

-- Adds a finished flight, newest first, and pays its coins. A flight that carried no
-- animals pays but is not written down. Flights flown at night are counted. Only the newest cfg.Logbook.MaxEntries flights
-- are kept in full; the totals remember the rest. A flight flown as the checkride that
-- is due, and passed, counts as one; any other loses the mark. Returns the cleaned
-- entry, or nil.
function Logbook.record(cfg, book, rawEntry, now)
	local entry = Logbook.cleanEntry(cfg, rawEntry)
	if not entry then
		return nil
	end
	local due = Ratings.checkride(cfg, book)
	if entry.Checkride and due and due.Key == entry.Checkride and Ratings.passes(due, entry) then
		book.Checkrides = (book.Checkrides or 0) + 1
	else
		entry.Checkride = nil
	end
	entry.When = wholeNumber(now, 0, 4102444800)
	book.Coins += entry.Payout
	if #entry.Animals > 0 then
		book.Flights += 1
		if entry.Time == "night" then
			book.Night += 1
		end
		book.Animals += #entry.Animals
		for _, animal in entry.Animals do
			if entry.Delivered and animal.Calm >= 1 then
				book.Relaxed += 1
			end
		end
		table.insert(book.Entries, 1, entry)
		while #book.Entries > cfg.Logbook.MaxEntries do
			table.remove(book.Entries)
		end
	end
	return entry
end

-- An entry in words: a heading, then a line for each animal.
function Logbook.describe(cfg, entry)
	local reason = reasonNamed(cfg, entry.Reason)
	local from = Requests.stripNamed(cfg, entry.From).Town
	local to = Requests.stripNamed(cfg, entry.To).Town
	local lines = {}
	for _, logged in entry.Animals do
		local animal = animalNamed(cfg, logged.Name)
		local how
		if entry.Delivered then
			how = Requests.arrival(logged.Mood, logged.Calm)
		else
			how = "is safe, but did not reach where it was going"
		end
		if logged.Sick then
			how ..= ", and was sick on the way"
		end
		table.insert(lines, string.format("%s the %s %s.", animal.Name, animal.Kind, how))
	end
	local news = {}
	if entry.Heard then
		for _, logged in entry.Animals do
			table.insert(news, Logbook.news(cfg, entry, logged))
		end
	end
	local logged = timeNamed(cfg, entry.Time).Logged
	return {
		news = news,
		label = reason.Label,
		color = reason.Color,
		route = string.format("%s to %s", from, to),
		detail = string.format(
			"%d coins, %d s%s%s",
			entry.Payout,
			entry.Seconds,
			if logged ~= "" then ", " .. logged else "",
			if entry.Checkride then ". Checkride passed: " .. Ratings.named(cfg, entry.Checkride).Name else ""
		),
		animals = lines,
	}
end

return Logbook
