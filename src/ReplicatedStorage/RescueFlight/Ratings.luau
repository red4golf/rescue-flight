-- Pilot ratings: the milestones a pilot earns by flying, each of which opens a kind of
-- request. A rating takes two things: the logbook's totals must show what it asks
-- for, and then its checkride must be flown (the logbook counts those passed, in
-- Checkrides). Both are kept by the server, so a client cannot award itself one.
-- Pure rules: no instances, no storage. The ladder is cfg.Ratings, lowest first.

local Ratings = {}

-- What a rating may ask for, and the logbook total each is counted from.
local NEEDS = {
	{ Key = "Flights", One = "flight", Many = "flights" },
	{ Key = "Animals", One = "animal flown", Many = "animals flown" },
	{ Key = "Relaxed", One = "relaxed arrival", Many = "relaxed arrivals" },
}

local function total(book, key)
	local value = book and book[key]
	return if type(value) == "number" then value else 0
end

local function earned(rating, book)
	for _, need in NEEDS do
		if total(book, need.Key) < (rating[need.Key] or 0) then
			return false
		end
	end
	return true
end

local function passed(book)
	local value = book and book.Checkrides
	return if type(value) == "number" then value else 0
end

-- The rating with this key and its place on the ladder, or nil.
function Ratings.named(cfg, key)
	for index, rating in cfg.Ratings do
		if rating.Key == key then
			return rating, index
		end
	end
	return nil
end

-- The pilot's rating and its place on the ladder: the highest one whose totals are
-- in the logbook and whose checkride is passed, with every one below it. A pilot
-- always holds the first.
function Ratings.of(cfg, book)
	local held = 1
	for index = 2, #cfg.Ratings do
		if not earned(cfg.Ratings[index], book) or passed(book) < index - 1 then
			break
		end
		held = index
	end
	return cfg.Ratings[held], held
end

-- The rating whose checkride is due: the next one up, once the logbook shows what it
-- asks for. Nil if there is more flying to do first, or nothing left to earn.
function Ratings.checkride(cfg, book)
	local _, held = Ratings.of(cfg, book)
	local rating = cfg.Ratings[held + 1]
	if rating and rating.Checkride and earned(rating, book) then
		return rating
	end
	return nil
end

-- Whether a flight (a logbook entry) passes the rating's checkride: the animals were
-- delivered, at night if the checkride is a night one.
function Ratings.passes(rating, entry)
	local ride = rating.Checkride
	return ride ~= nil and entry.Delivered == true and #entry.Animals > 0 and (not ride.Night or entry.Time == "night")
end

-- Whether the pilot holds the rating with this key, or a higher one.
function Ratings.holds(cfg, book, key)
	local _, wanted = Ratings.named(cfg, key)
	local _, held = Ratings.of(cfg, book)
	return wanted ~= nil and held >= wanted
end

-- The next rating up and how far along the pilot is: a list of { have, need, label },
-- one for each thing it asks for. Nil at the top of the ladder.
function Ratings.next(cfg, book)
	local _, held = Ratings.of(cfg, book)
	local rating = cfg.Ratings[held + 1]
	if not rating then
		return nil
	end
	local progress = {}
	for _, need in NEEDS do
		local wanted = rating[need.Key] or 0
		if wanted > 0 then
			table.insert(progress, { have = math.min(total(book, need.Key), wanted), need = wanted, label = if wanted == 1 then need.One else need.Many, one = need.One, many = need.Many })
		end
	end
	return rating, progress
end

-- "5 of 8 flights, 2 of 6 relaxed arrivals"
function Ratings.progressWords(progress)
	local parts = {}
	for _, item in progress do
		table.insert(parts, string.format("%d of %d %s", item.have, item.need, item.label))
	end
	return table.concat(parts, ", ")
end

-- "2 more flights and 1 more relaxed arrival": what is still to do.
function Ratings.remainingWords(progress)
	local parts = {}
	for _, item in progress do
		local left = item.need - item.have
		if left > 0 then
			table.insert(parts, string.format("%d more %s", left, if left == 1 then item.one else item.many))
		end
	end
	return table.concat(parts, " and ")
end

-- What dispatch will offer a pilot who holds the rating at this place on the ladder
-- (see Ratings.of), gathered from that rating and every one below it:
--   Reasons   the keys of the reasons offered, as a set
--   MaxLeg    the longest hop with animals aboard
--   Storms    whether a route may run through the storm
--   Night     whether flights are flown at sunset and at night
--   BigLoads  whether a plane with the room is offered the larger groups
function Ratings.allowed(cfg, held)
	local allowed = { Reasons = {}, MaxLeg = cfg.ShortLeg or cfg.MaxLeg, Storms = false, Night = false, BigLoads = false }
	for index = 1, math.clamp(held or 1, 1, #cfg.Ratings) do
		local rating = cfg.Ratings[index]
		for _, key in rating.Reasons or {} do
			allowed.Reasons[key] = true
		end
		if rating.LongRoutes then
			allowed.MaxLeg = cfg.MaxLeg
		end
		allowed.Storms = allowed.Storms or rating.Storms == true
		allowed.Night = allowed.Night or rating.Night == true
		allowed.BigLoads = allowed.BigLoads or rating.BigLoads == true
	end
	return allowed
end

-- The same, for the pilot whose logbook this is.
function Ratings.allowedFor(cfg, book)
	local _, held = Ratings.of(cfg, book)
	return Ratings.allowed(cfg, held)
end

-- Whether the pilot may buy this plane; if not, also the rating it waits for.
function Ratings.mayFly(cfg, book, plane)
	if not plane.Rating or Ratings.holds(cfg, book, plane.Rating) then
		return true
	end
	return false, Ratings.named(cfg, plane.Rating)
end

return Ratings
