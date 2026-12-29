-- Requests from dispatch: which animals need to go where, why, what the plane can
-- carry at once, how the animals take to the flight, and what it all pays.
-- Pure rules: no instances, no input reading, no rendering.

local Requests = {}

local function flatDistance(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function stripNamed(cfg, name)
	for _, strip in cfg.Strips do
		if strip.Name == name then
			return strip
		end
	end
	return nil
end
Requests.stripNamed = stripNamed

local function shuffled(list, rng)
	local out = table.clone(list)
	for i = #out, 2, -1 do
		local j = rng:NextInteger(1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

-- "Biscuit", "Biscuit and Pepper", "Biscuit, Pepper and Clover".
function Requests.names(animals)
	local names = {}
	for _, animal in animals do
		table.insert(names, animal.Name)
	end
	if #names <= 1 then
		return names[1] or ""
	end
	return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- True when the straight line from a to b passes through a storm cell.
function Requests.crossesStorm(weather, a, b)
	local dx, dz = b.X - a.X, b.Z - a.Z
	local length2 = dx * dx + dz * dz
	for _, cell in weather.cells do
		local ax, az = a.X - cell.Center.X, a.Z - cell.Center.Z
		local along = if length2 > 0 then math.clamp(-(ax * dx + az * dz) / length2, 0, 1) else 0
		local px, pz = ax + dx * along, az + dz * along
		if px * px + pz * pz < cell.Radius * cell.Radius then
			return true
		end
	end
	return false
end

-- The plane with this key, or nil.
function Requests.planeNamed(cfg, key)
	for _, plane in cfg.Planes do
		if plane.Key == key then
			return plane
		end
	end
	return nil
end

-- Whether a request is one the pilot's rating opens (`allowed`, from Ratings.allowed;
-- nil allows everything): its reason, the length of its hop, and whether its route
-- runs through the storm. Used for requests that were not dealt by Requests.roll,
-- such as a load from a job the pilots share. Group size is not held against those.
function Requests.permits(cfg, request, allowed)
	if not allowed then
		return true
	end
	if not allowed.Reasons[request.Reason.Key] then
		return false
	end
	if request.Stormy and not allowed.Storms then
		return false
	end
	local pickup, dropoff = stripNamed(cfg, request.Pickup), stripNamed(cfg, request.Dropoff)
	return flatDistance(pickup.Center, dropoff.Center) <= allowed.MaxLeg
end

-- The most animals dispatch will ask this plane to move for a reason. `allowed`
-- (optional, from Ratings.allowed) can hold a pilot to the usual groups.
function Requests.maxAnimals(reason, plane, allowed)
	local big = plane.BigRequests and (allowed == nil or allowed.BigLoads)
	return if big then reason.BigAnimals or reason.MaxAnimals else reason.MaxAnimals
end

-- The crate spaces and the weight, crates included, that a group of animals takes up.
function Requests.loadOf(animals)
	local spaces, weight = 0, 0
	for _, animal in animals do
		spaces += animal.Space
		weight += animal.Weight
	end
	return spaces, weight
end

-- The pounds of animals a plane can lift with its tanks this full (1 is full): what
-- it lifts on full tanks, less the pilot, plus the weight of the fuel left behind.
function Requests.liftable(plane, fuelLevel)
	return plane.Payload - plane.PilotWeight + (1 - (fuelLevel or 1)) * (plane.FuelWeight or 0)
end

-- The fullest of cfg.FuelLevels the plane can take off on with these animals aboard.
-- A load too heavy even for the lightest gets the lightest.
function Requests.maxFuel(cfg, animals, plane)
	plane = plane or cfg.Planes[1]
	local _, weight = Requests.loadOf(animals)
	local levels = cfg.FuelLevels or { 1 }
	for _, level in levels do
		if weight <= Requests.liftable(plane, level) then
			return level
		end
	end
	return levels[#levels]
end

-- What FlightModel needs to know about the weight aboard (its s.weight).
function Requests.weightOf(cfg, animals, plane)
	plane = plane or cfg.Planes[1]
	local _, weight = Requests.loadOf(animals)
	return { cargo = weight, fuelWeight = plane.FuelWeight or 0, burnPerPound = plane.BurnPerPound, speedPerPound = plane.SpeedPerPound or 0 }
end

-- Splits animals into the loads the plane can carry, biggest animals first. Each load
-- fits the plane's crate spaces and what it can lift, fuelled as light as cfg.FuelLevels
-- allows, once the pilot is aboard. `plane` here and below is one of cfg.Planes; left
-- out, it is the starter plane.
function Requests.trips(cfg, animals, plane)
	plane = plane or cfg.Planes[1]
	local levels = cfg.FuelLevels or { 1 }
	local liftable = Requests.liftable(plane, levels[#levels])
	local bySize = table.clone(animals)
	table.sort(bySize, function(a, b)
		if a.Space ~= b.Space then
			return a.Space > b.Space
		end
		return a.Weight > b.Weight
	end)
	local loads = {}
	for _, animal in bySize do
		local placed = false
		for _, load in loads do
			local spaces, weight = Requests.loadOf(load)
			if spaces + animal.Space <= plane.Spaces and weight + animal.Weight <= liftable then
				table.insert(load, animal)
				placed = true
				break
			end
		end
		if not placed then
			table.insert(loads, { animal })
		end
	end
	return loads
end

-- How much faster the plane burns fuel with these animals aboard: weight costs range.
function Requests.loadBurn(cfg, animals, plane)
	local _, weight = Requests.loadOf(animals)
	return 1 + weight * (plane or cfg.Planes[1]).BurnPerPound
end

-- Puts a request together from its parts and works out what it takes and pays.
local function makeRequest(cfg, from, route, reason, animals, moods, plane, weather)
	local loads = Requests.trips(cfg, animals, plane)
	local spaces, weight = Requests.loadOf(animals)
	local out = flatDistance(from.Center, route.pickup.Center)
	local leg = flatDistance(route.pickup.Center, route.dropoff.Center)
	-- Every trip after the first flies the leg back empty and then loaded again.
	local distance = out + leg * (2 * #loads - 1)
	return {
		Reason = reason,
		Pickup = route.pickup.Name,
		Dropoff = route.dropoff.Name,
		Animals = animals,
		Moods = moods,
		Trips = #loads,
		Spaces = spaces,
		Weight = weight,
		Pay = reason.Base + (#loads - 1) * cfg.ExtraTripPay + math.max(0, #animals - reason.MaxAnimals) * cfg.ExtraAnimalPay,
		Distance = distance,
		Par = distance / cfg.CruiseSpeed * cfg.ParFactor,
		Stormy = weather ~= nil
			and (Requests.crossesStorm(weather, from.Center, route.pickup.Center) or Requests.crossesStorm(weather, route.pickup.Center, route.dropoff.Center)),
	}
end

-- The one request a brand-new pilot is offered, parked at the strip named `fromName`:
-- an adoption, one friendly dog, from the nearest strip and back. It is flown in calm
-- weather (the caller's job), so nothing on it can go badly wrong.
-- A request for these animals on this route, for a plane parked at fromName.
function Requests.make(cfg, fromName, pickupName, dropoffName, reason, animals, moods, plane, weather)
	return makeRequest(cfg, stripNamed(cfg, fromName), { pickup = stripNamed(cfg, pickupName), dropoff = stripNamed(cfg, dropoffName) }, reason, animals, moods, plane or cfg.Planes[1], weather)
end

-- The checkride for a rating (an entry of cfg.Ratings with a Checkride): one set
-- request from wherever the plane is parked. Its route is the shortest that fits what
-- the checkride asks for: through the storm with the animals aboard or clear of it,
-- longer than a new pilot's hops or not. request.Checkride says which rating it is for.
-- `others` are requests already on the board: their animals are left to them.
function Requests.checkride(cfg, rng, rating, fromName, plane, weather, others)
	local ride = rating.Checkride
	plane = plane or cfg.Planes[1]
	local from = stripNamed(cfg, fromName)
	local reason = cfg.Reasons[1]
	for _, candidate in cfg.Reasons do
		if candidate.Key == ride.Reason then
			reason = candidate
		end
	end
	local best, bestScore, bestLength
	for _, pickup in cfg.Strips do
		for _, dropoff in cfg.Strips do
			local leg = flatDistance(pickup.Center, dropoff.Center)
			if pickup.Name ~= fromName and dropoff.Name ~= pickup.Name and leg <= (cfg.MaxLeg or math.huge) then
				local score = 0
				if weather then
					local loaded = Requests.crossesStorm(weather, pickup.Center, dropoff.Center)
					if ride.Storm then
						score += if loaded then 2 else 0
					elseif loaded or Requests.crossesStorm(weather, from.Center, pickup.Center) then
						score -= 2
					end
				end
				local long = leg > (cfg.ShortLeg or 0)
				score += if (ride.Long == true) == long then 1 else 0
				local length = flatDistance(from.Center, pickup.Center) + leg
				if not best or score > bestScore or (score == bestScore and length < bestLength) then
					best, bestScore, bestLength = { pickup = pickup, dropoff = dropoff }, score, length
				end
			end
		end
	end
	local taken = {}
	for _, other in others or {} do
		for _, animal in other.Animals do
			taken[animal.Name] = true
		end
	end
	local own = {}
	for _, animal in cfg.Animals do
		if not animal.Team and not taken[animal.Name] then
			table.insert(own, animal)
		end
	end
	local animals, moods = {}, {}
	for _, animal in shuffled(own, rng) do
		if #animals >= (ride.Animals or 1) then
			break
		end
		table.insert(animals, animal)
		if #Requests.trips(cfg, animals, plane) > reason.MaxTrips then
			table.remove(animals)
		else
			moods[animal.Name] = if ride.Scared then "scared" else "playful"
		end
	end
	local request = makeRequest(cfg, from, best, reason, animals, moods, plane, weather)
	request.Checkride = { Key = rating.Key, Name = rating.Name, Task = ride.Task, Night = ride.Night == true }
	return request
end

function Requests.firstFlight(cfg, fromName, plane)
	plane = plane or cfg.Planes[1]
	local from = stripNamed(cfg, fromName)
	local pickup
	for _, strip in cfg.Strips do
		if strip.Name ~= fromName and (not pickup or flatDistance(from.Center, strip.Center) < flatDistance(from.Center, pickup.Center)) then
			pickup = strip
		end
	end
	local reason
	for _, candidate in cfg.Reasons do
		if candidate.Key == "adoption" then
			reason = candidate
		end
	end
	local animal = cfg.Animals[1]
	return makeRequest(cfg, from, { pickup = pickup, dropoff = from }, reason, { animal }, { [animal.Name] = "playful" }, plane, nil)
end

-- Offers cfg.RequestCount requests to a pilot parked at the strip named `fromName`.
-- Each picks up at another strip and drops off somewhere other than its pickup. No
-- two share a route, a reason or an animal, and none needs more trips than its reason
-- allows. `weather` (optional) marks the requests whose direct route runs through the storm.
-- `allowed` (optional, from Ratings.allowed) is what the pilot's rating opens: which
-- reasons, how long a hop, whether a route may cross the storm, and whether a plane
-- with the room gets the larger groups. Where that would leave no route at all, the
-- limit that emptied the board is set aside. Left out, everything is offered.
function Requests.roll(cfg, rng, fromName, weather, plane, allowed)
	plane = plane or cfg.Planes[1]
	local from = stripNamed(cfg, fromName)
	local function routesWithin(maxLeg)
		local found = {}
		for _, pickup in cfg.Strips do
			if pickup.Name ~= fromName then
				for _, dropoff in cfg.Strips do
					local tooFar = flatDistance(pickup.Center, dropoff.Center) > maxLeg
					if dropoff.Name ~= pickup.Name and not tooFar then
						table.insert(found, { pickup = pickup, dropoff = dropoff })
					end
				end
			end
		end
		return found
	end
	local routes = routesWithin(math.min(cfg.MaxLeg or math.huge, if allowed then allowed.MaxLeg else math.huge))
	if #routes == 0 then
		routes = routesWithin(cfg.MaxLeg or math.huge)
	end
	if allowed and not allowed.Storms and weather then
		local clear = {}
		for _, route in routes do
			if not Requests.crossesStorm(weather, from.Center, route.pickup.Center) and not Requests.crossesStorm(weather, route.pickup.Center, route.dropoff.Center) then
				table.insert(clear, route)
			end
		end
		if #clear > 0 then
			routes = clear
		end
	end
	routes = shuffled(routes, rng)
	local offered = cfg.Reasons
	if allowed then
		offered = {}
		for _, reason in cfg.Reasons do
			if allowed.Reasons[reason.Key] then
				table.insert(offered, reason)
			end
		end
	end
	local reasons = shuffled(offered, rng)
	-- Animals are dealt from the end of the pool; a featured animal goes there first.
	-- (Team animals are kept for the requests that pilots share.)
	local own = {}
	for _, animal in cfg.Animals do
		if not animal.Team then
			table.insert(own, animal)
		end
	end
	local pool = shuffled(own, rng)
	for index, animal in pool do
		if animal.Name == cfg.FeaturedAnimal then
			table.insert(pool, table.remove(pool, index))
			break
		end
	end

	local requests = {}
	for index = 1, math.min(cfg.RequestCount, #routes, #reasons) do
		local route, reason = routes[index], reasons[index]
		local wanted = rng:NextInteger(reason.MinAnimals, Requests.maxAnimals(reason, plane, allowed))
		local animals = {}
		for at = #pool, 1, -1 do
			if #animals >= wanted then
				break
			end
			-- An animal that would mean one trip too many stays in the pool for another request.
			table.insert(animals, pool[at])
			if #Requests.trips(cfg, animals, plane) > reason.MaxTrips then
				table.remove(animals)
			else
				table.remove(pool, at)
			end
		end
		local moods, scared = {}, 0
		for _, animal in animals do
			local isScared = rng:NextNumber() < reason.ScaredChance
			moods[animal.Name] = if isScared then "scared" else "playful"
			scared += if isScared then 1 else 0
		end
		table.insert(requests, makeRequest(cfg, from, route, reason, animals, moods, plane, weather))
	end
	return requests
end

-- How settled an animal is, from 0 (shaking) to 1 (relaxed). A scared one starts at 0
-- and a playful one at 1. Clear air, gently flown, settles them; a storm or rough
-- handling unsettles them.
function Requests.startCalm(mood)
	return if mood == "scared" then 0 else 1
end

-- How hard the plane is being handled right now, from 0 (gentle) to 1 (thrown about).
-- `steer` is how far the controls are held over, 0 to 1.
function Requests.handling(cfg, steer, boosting)
	local t = cfg.Temperament
	local rough = math.clamp((steer - t.GentleSteer) / (1 - t.GentleSteer), 0, 1)
	return if boosting then math.max(rough, t.BoostRough) else rough
end

-- `rough` (optional) is the handling, averaged over a moment.
function Requests.settle(cfg, calm, dt, inStorm, rough)
	local t = cfg.Temperament
	rough = rough or 0
	local change = 0
	if rough > t.RoughAbove then
		change = -t.RoughUnsettle * (rough - t.RoughAbove) / (1 - t.RoughAbove) * dt
	elseif not inStorm then
		change = dt / t.SettleSeconds * (1 - rough / t.RoughAbove)
	end
	if inStorm then
		change -= t.StormUnsettle * dt
	end
	return math.clamp(calm + change, 0, 1)
end

-- A treat from the pilot.
function Requests.treat(cfg, calm)
	return math.clamp(calm + cfg.Temperament.TreatCalm, 0, 1)
end

-- The chance, per second in the air, that an animal is sick. A very nervous one may
-- be at any time; in a storm or under rough handling any unsettled one may be.
function Requests.sickChance(cfg, calm, inStorm, rough)
	local t = cfg.Temperament
	local chance = if calm < t.SickBelow then t.SickNervous else 0
	if inStorm or (rough or 0) > t.RoughAbove then
		chance += t.SickBumpy * (1 - calm)
	end
	return chance
end

function Requests.jolt(cfg, calm)
	return math.clamp(calm - cfg.Temperament.RoughLanding, 0, 1)
end

-- How an animal comes out of the plane, in words, and whether it arrived relaxed.
function Requests.arrival(mood, calm)
	if calm >= 1 then
		return if mood == "scared" then "arrived relaxed" else "bounded out happy", true
	elseif mood ~= "scared" then
		return "came out a little shaken", false
	elseif calm >= 0.5 then
		return "settled down on the way", false
	end
	return "is still nervous", false
end

-- The bonus for a quick flight: it shrinks to nothing as time in the air reaches par.
function Requests.timeBonus(request, elapsed)
	local reason = request.Reason
	return math.clamp(math.floor((request.Par - elapsed) * reason.BonusRate), 0, reason.BonusMax)
end

-- Returns the payout for a finished request, then the time bonus, the rough-landing
-- penalty, the care bonus and the cleaning cost inside it. `relaxed` is how many
-- animals arrived relaxed and `sick` how many were sick on the way.
function Requests.payout(cfg, request, elapsed, roughLandings, relaxed, sick)
	local bonus = Requests.timeBonus(request, elapsed)
	local penalty = roughLandings * cfg.RoughLandingPenalty
	local care = (relaxed or 0) * cfg.Temperament.CareBonus
	local cleanup = (sick or 0) * cfg.Temperament.CleanupPenalty
	local base = request.Pay or request.Reason.Base
	return math.max(0, base + bonus + care - penalty - cleanup), bonus, penalty, care, cleanup
end

-- The words on a request: who is asking, why, and what is said at the hand-over.
function Requests.describe(cfg, request)
	local pickup = stripNamed(cfg, request.Pickup).Town
	local dropoff = stripNamed(cfg, request.Dropoff).Town
	local names = Requests.names(request.Animals)
	local many = #request.Animals > 1
	local are = if many then "are" else "is"
	local key = request.Reason.Key
	local why, done
	-- A load from a job the pilots share (request.Team) has its own story.
	local team = request.Team
	if request.Checkride then
		why = string.format("Your checkride: %s. Deliver %s safely for your %s certificate.", request.Checkride.Task, if many then "them" else names, request.Checkride.Name)
		done = string.format("%s %s safely in %s.", names, are, dropoff)
	elseif team and team.Kind == "relay" then
		local final = stripNamed(cfg, team.Final).Town
		if team.Leg < team.Legs then
			why = string.format("A relay to a new family in %s. Fly this leg: another pilot, or you, takes over at %s.", final, dropoff)
			done = string.format("%s %s resting at %s, ready for the next leg to %s.", names, are, dropoff, final)
		else
			why = string.format("The last leg of a relay. The family in %s is waiting for %s.", dropoff, if many then "them" else names)
			done = string.format("%s met %s new family in %s. The relay is complete.", names, if many then "their" else "a", dropoff)
		end
	elseif team then
		why = string.format("%s Animal Shelter is closing: %d animals must go. Every pilot can help.", pickup, team.Total)
		done = string.format("%s %s settling in at %s Rescue.", names, are, dropoff)
	elseif key == "disaster" then
		why = string.format("Floodwater is rising at %s. %s is taking in evacuees.", pickup, dropoff)
		done = string.format("%s %s safe and dry in %s.", names, are, dropoff)
	elseif key == "medical" then
		why = string.format("%s %s a vet that %s does not have. The clinic in %s is ready.", names, if many then "need" else "needs", pickup, dropoff)
		done = string.format("%s %s with the vet in %s.", names, are, dropoff)
	elseif key == "adoption" then
		why = string.format("A family in %s is waiting to adopt %s.", dropoff, if many then "them" else names)
		done = string.format("%s met %s new family in %s.", names, if many then "their" else "a", dropoff)
	else
		why = string.format("The shelter is out of room. %s Rescue has space.", dropoff)
		done = string.format("%s %s settling in at %s Rescue.", names, are, dropoff)
	end
	return { shelter = pickup .. " Animal Shelter", why = why, done = done }
end

return Requests
