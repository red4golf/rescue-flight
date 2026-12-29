-- Keeps each pilot's logbook while they play, and loads and saves it.
-- In Studio this lives at ServerStorage.RescueFlight.Profiles.
-- The store is passed in, so tests can use a fake one: it needs GetAsync(key) and
-- UpdateAsync(key, callback), like a Roblox data store. A nil store, or one whose
-- calls fail (an unpublished place has no data stores), means nothing is saved and
-- the logbook lasts only for the session.

local Profiles = {}
Profiles.__index = Profiles

-- Keys carry the user ID in a fixed pattern, so Roblox can delete a player's data
-- automatically when they ask to be forgotten.
function Profiles.key(userId)
	return "User_" .. userId
end

function Profiles.new(cfg, Logbook, store)
	-- owed: coins for pilots who are not in the game and whose saved logbook could not
	-- be reached, by user ID, until they next load here.
	return setmetatable({ cfg = cfg, Logbook = Logbook, store = store, sessions = {}, owed = {} }, Profiles)
end

-- Loads a pilot's logbook, or starts a new one. Returns the logbook, whether
-- storage could be read, and the flights that news has just arrived for (see
-- Logbook.hear): a pilot coming back hears about every flight from before. If storage
-- could not be read nothing is written back for this session, so a failed load can
-- never overwrite a saved logbook with an empty one.
function Profiles:load(userId)
	local session = self.sessions[userId]
	if session then
		return session.book, session.stored, {}
	end
	local stored, raw = false, nil
	if self.store then
		stored, raw = pcall(function()
			return self.store:GetAsync(Profiles.key(userId))
		end)
	end
	session = { book = self.Logbook.clean(self.cfg, if stored then raw else nil), stored = stored, dirty = false, lastRecord = nil }
	self.sessions[userId] = session
	local fresh = self.Logbook.hear(self.cfg, session.book, true)
	session.dirty = #fresh > 0
	if self.owed[userId] then
		session.book.Coins += self.owed[userId]
		self.owed[userId] = nil
		session.dirty = true
	end
	return session.book, session.stored, fresh
end

-- Writes a pilot's logbook if it has changed. Returns true if it is safely stored.
function Profiles:save(userId)
	local session = self.sessions[userId]
	if not session or not session.stored then
		return false
	end
	if not session.dirty then
		return true
	end
	local book = session.book
	local ok = pcall(function()
		self.store:UpdateAsync(Profiles.key(userId), function()
			return book, { userId }
		end)
	end)
	if ok then
		session.dirty = false
	end
	return ok
end

-- Records a flight a client reports. Returns the logbook and the earlier flights
-- that news has just arrived for, or nil if the report was refused: no session, not
-- a real entry, or sooner after the last one than any flight could be.
function Profiles:record(userId, rawEntry, now)
	local session = self.sessions[userId]
	if not session then
		return nil
	end
	if session.lastRecord and now - session.lastRecord < self.cfg.Logbook.MinSecondsBetween then
		return nil
	end
	local entry = self.Logbook.record(self.cfg, session.book, rawEntry, now)
	if not entry then
		return nil
	end
	session.lastRecord = now
	session.dirty = true
	return session.book, self.Logbook.hear(self.cfg, session.book, false)
end

-- Buys a plane for a pilot, or (with `owned`) switches to one they own. Returns the
-- logbook, or nil if it was refused.
function Profiles:plane(userId, key, owned)
	local session = self.sessions[userId]
	if not session then
		return nil
	end
	local ok
	if owned then
		ok = self.Logbook.choose(self.cfg, session.book, key)
	else
		ok = self.Logbook.buy(self.cfg, session.book, key)
	end
	if not ok then
		return nil
	end
	session.dirty = true
	return session.book
end

-- For tests in Studio: gives a pilot who is here the totals of someone with this many
-- flights, two animals on each and one of the two arriving relaxed, and `checkrides`
-- checkrides passed (every one, if not given).
function Profiles:logged(userId, flights, checkrides)
	local session = self.sessions[userId]
	if not session or type(flights) ~= "number" or flights ~= flights then
		return
	end
	flights = math.clamp(math.floor(flights), 0, 100000)
	session.book.Flights = flights
	session.book.Animals = flights * 2
	session.book.Relaxed = flights
	session.book.Checkrides = math.clamp(math.floor(if type(checkrides) == "number" then checkrides else math.huge), 0, #self.cfg.Ratings - 1)
	session.dirty = true
end

-- Gives a pilot coins: a team request's bonus, or a test's in Studio. For a pilot who
-- has left the game they are added to the saved logbook, or failing that kept until
-- the pilot next loads here. (This yields when it has to reach the store.)
function Profiles:grant(userId, coins)
	if type(coins) ~= "number" or coins ~= coins then
		return
	end
	coins = math.floor(coins)
	local session = self.sessions[userId]
	if session then
		session.book.Coins = math.max(0, session.book.Coins + coins)
		session.dirty = true
		return
	end
	local written = false
	if self.store then
		pcall(function()
			self.store:UpdateAsync(Profiles.key(userId), function(raw)
				if type(raw) ~= "table" then
					return nil -- nothing saved yet: leave it alone
				end
				raw.Coins = math.max(0, (tonumber(raw.Coins) or 0) + coins)
				written = true
				return raw, { userId }
			end)
		end)
	end
	-- They may have come back while the store was being reached.
	session = self.sessions[userId]
	if session then
		session.book.Coins = math.max(0, session.book.Coins + coins)
		session.dirty = session.dirty or not written
	elseif not written then
		self.owed[userId] = (self.owed[userId] or 0) + coins
	end
end

-- Saves and forgets a pilot who has left.
function Profiles:release(userId)
	local saved = self:save(userId)
	self.sessions[userId] = nil
	return saved
end

return Profiles
