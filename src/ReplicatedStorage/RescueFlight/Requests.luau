-- Requests from dispatch: which animals need to go where, why, and what it pays.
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

-- Offers cfg.RequestCount requests to a pilot parked at the strip named `fromName`.
-- Each picks up at another strip and drops off somewhere other than its pickup. No
-- two share a route, a reason or an animal. `weather` (optional) marks the requests
-- whose direct route runs through the storm.
function Requests.roll(cfg, rng, fromName, weather)
	local from = stripNamed(cfg, fromName)
	local routes = {}
	for _, pickup in cfg.Strips do
		if pickup.Name ~= fromName then
			for _, dropoff in cfg.Strips do
				if dropoff.Name ~= pickup.Name then
					table.insert(routes, { pickup = pickup, dropoff = dropoff })
				end
			end
		end
	end
	routes = shuffled(routes, rng)
	local reasons = shuffled(cfg.Reasons, rng)
	-- Animals are dealt from the end of the pool; a featured animal goes there first.
	local pool = shuffled(cfg.Animals, rng)
	for index, animal in pool do
		if animal.Name == cfg.FeaturedAnimal then
			table.insert(pool, table.remove(pool, index))
			break
		end
	end

	local requests = {}
	for index = 1, math.min(cfg.RequestCount, #routes, #reasons) do
		local route, reason = routes[index], reasons[index]
		local animals = {}
		for _ = 1, math.min(rng:NextInteger(reason.MinAnimals, reason.MaxAnimals), #pool) do
			table.insert(animals, table.remove(pool))
		end
		local out = flatDistance(from.Center, route.pickup.Center)
		local back = flatDistance(route.pickup.Center, route.dropoff.Center)
		table.insert(requests, {
			Reason = reason,
			Pickup = route.pickup.Name,
			Dropoff = route.dropoff.Name,
			Animals = animals,
			Distance = out + back,
			Par = (out + back) / cfg.CruiseSpeed * cfg.ParFactor,
			Stormy = weather ~= nil
				and (Requests.crossesStorm(weather, from.Center, route.pickup.Center) or Requests.crossesStorm(weather, route.pickup.Center, route.dropoff.Center)),
		})
	end
	return requests
end

-- The bonus for a quick flight: it shrinks to nothing as time in the air reaches par.
function Requests.timeBonus(request, elapsed)
	local reason = request.Reason
	return math.clamp(math.floor((request.Par - elapsed) * reason.BonusRate), 0, reason.BonusMax)
end

-- Returns the payout for a finished request, then the bonus and penalty inside it.
function Requests.payout(cfg, request, elapsed, roughLandings)
	local bonus = Requests.timeBonus(request, elapsed)
	local penalty = roughLandings * cfg.RoughLandingPenalty
	return math.max(0, request.Reason.Base + bonus - penalty), bonus, penalty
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
	if key == "disaster" then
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
