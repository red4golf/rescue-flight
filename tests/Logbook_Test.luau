-- Tests for ReplicatedStorage.RescueFlight.Logbook and ServerStorage.RescueFlight.Profiles.
-- In Studio this lives at ServerStorage.UnitTest.Cases.Logbook_Test and is run by
-- ServerStorage.UnitTest.RunUnitTest during a playtest (see tests/RunUnitTest.luau).
-- Covers what goes in the logbook, what is refused, and loading and saving with a fake store.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local cfg = require(ReplicatedStorage.RescueFlight.Config)
	local Logbook = require(ReplicatedStorage.RescueFlight.Logbook)
	local Profiles = require(ServerStorage.RescueFlight.Profiles)
	local expect = t.expect

	local function flight(overrides)
		local entry = {
			Reason = "adoption",
			From = "Remote",
			To = "Home",
			Delivered = true,
			Seconds = 120,
			Payout = 130,
			Animals = { { Name = "Biscuit", Mood = "scared", Calm = 1, Sick = false }, { Name = "Clover", Mood = "playful", Calm = 0.7, Sick = true } },
		}
		for key, value in overrides or {} do
			entry[key] = value
		end
		return entry
	end

	-- A stand-in for a data store. `fail` makes every call error, like an unpublished place.
	local function fakeStore(fail)
		local store = { data = {}, writes = 0, userIds = {} }
		function store:GetAsync(key)
			if fail then
				error("no data stores here")
			end
			return self.data[key]
		end
		function store:UpdateAsync(key, callback)
			if fail then
				error("no data stores here")
			end
			local value, userIds = callback(self.data[key])
			-- Stored values are copies, as they are in a real store.
			self.data[key] = game:GetService("HttpService"):JSONDecode(game:GetService("HttpService"):JSONEncode(value))
			self.userIds[key] = userIds
			self.writes += 1
		end
		return store
	end

	t.test("a new logbook is empty", function()
		local book = Logbook.new()
		expect.equal(book.Coins, 0)
		expect.equal(book.Flights, 0)
		expect.equal(#book.Entries, 0)
	end)

	t.test("recording a flight pays its coins and counts its animals", function()
		local book = Logbook.new()
		local entry = Logbook.record(cfg, book, flight(), 1000)
		expect.truthy(entry)
		expect.equal(book.Coins, 130)
		expect.equal(book.Flights, 1)
		expect.equal(book.Animals, 2)
		expect.equal(book.Relaxed, 1)
		expect.equal(book.Entries[1].When, 1000)
		expect.equal(book.Entries[1].Animals[2].Sick, true)
	end)

	t.test("the newest flight comes first and old ones drop off the end", function()
		local book = Logbook.new()
		for index = 1, cfg.Logbook.MaxEntries + 5 do
			Logbook.record(cfg, book, flight({ Seconds = index }), index)
		end
		expect.equal(#book.Entries, cfg.Logbook.MaxEntries)
		expect.equal(book.Entries[1].Seconds, cfg.Logbook.MaxEntries + 5)
		expect.equal(book.Flights, cfg.Logbook.MaxEntries + 5)
	end)

	t.test("a flight with no animals pays but is not written down", function()
		local book = Logbook.new()
		Logbook.record(cfg, book, flight({ Delivered = false, Animals = {}, Payout = 999 }), 1)
		expect.equal(book.Coins, cfg.FuelOutPayoutEmpty)
		expect.equal(book.Flights, 0)
		expect.equal(#book.Entries, 0)
	end)

	t.test("refuses things that are not flights", function()
		local book = Logbook.new()
		expect.falsy(Logbook.record(cfg, book, nil, 1))
		expect.falsy(Logbook.record(cfg, book, "flight", 1))
		expect.falsy(Logbook.record(cfg, book, flight({ Reason = "bribe" }), 1))
		expect.falsy(Logbook.record(cfg, book, flight({ From = "Nowhere" }), 1))
		expect.falsy(Logbook.record(cfg, book, flight({ Animals = "many" }), 1))
		expect.equal(book.Coins, 0)
	end)

	t.test("holds a reported flight to what the game could produce", function()
		local reason = Logbook.reasonNamed(cfg, "adoption")
		local entry = Logbook.cleanEntry(cfg, flight({
			Payout = 1e9,
			Seconds = -5,
			Animals = {
				{ Name = "Biscuit", Mood = "furious", Calm = 7 },
				{ Name = "Biscuit", Mood = "scared", Calm = 0 },
				{ Name = "A dragon", Mood = "scared", Calm = 0 },
				{ Name = "Clover", Calm = 0 / 0 },
				{ Name = "Moose" },
			},
		}))
		expect.equal(entry.Payout, Logbook.maxPayout(cfg, reason))
		expect.equal(entry.Seconds, 0)
		expect.equal(#entry.Animals, reason.MaxAnimals)
		expect.equal(entry.Animals[1].Name, "Biscuit")
		expect.equal(entry.Animals[1].Mood, "playful")
		expect.equal(entry.Animals[1].Calm, 1)
		expect.equal(entry.Animals[2].Name, "Clover")
		expect.equal(entry.Animals[2].Calm, 0)
		-- A flight that did not deliver can only earn the out-of-fuel payout.
		expect.equal(Logbook.cleanEntry(cfg, flight({ Delivered = false, Payout = 500 })).Payout, cfg.FuelOutPayoutWithCargo)
	end)

	t.test("cleans a stored logbook, and nonsense gives a new one", function()
		expect.equal(Logbook.clean(cfg, nil).Coins, 0)
		expect.equal(Logbook.clean(cfg, "oops").Flights, 0)
		local book = Logbook.clean(cfg, { Coins = 250.9, Flights = 3, Animals = 5, Relaxed = 99, Entries = { flight(), "junk", flight({ Reason = "bribe" }) } })
		expect.equal(book.Coins, 250)
		expect.equal(book.Relaxed, 5)
		expect.equal(#book.Entries, 1)
	end)

	t.test("describes an entry in words", function()
		local book = Logbook.new()
		local words = Logbook.describe(cfg, Logbook.record(cfg, book, flight(), 1))
		expect.equal(words.label, "ADOPTION")
		expect.equal(words.route, "Pine Ridge to Gull Harbor")
		expect.truthy(words.animals[1]:find("Biscuit the beagle arrived relaxed"))
		expect.truthy(words.animals[2]:find("was sick on the way"))
		local diverted = Logbook.describe(cfg, Logbook.cleanEntry(cfg, flight({ Delivered = false, To = "Diversion" })))
		expect.truthy(diverted.animals[1]:find("is safe"))
	end)

	t.test("the time of day is written down, and night flights are counted", function()
		local book = Logbook.new()
		local night = Logbook.record(cfg, book, flight({ Time = "night" }), 1)
		expect.equal(night.Time, "night")
		expect.equal(book.Night, 1)
		expect.truthy(Logbook.describe(cfg, night).detail:find("at night"))
		-- An older entry with no time, or a made-up one, counts as a day flight.
		expect.equal(Logbook.record(cfg, book, flight(), 2000).Time, "day")
		expect.equal(Logbook.record(cfg, book, flight({ Time = "midnight feast" }), 3000).Time, "day")
		expect.equal(Logbook.record(cfg, book, flight({ Time = "dusk" }), 4000).Time, "dusk")
		expect.equal(book.Night, 1)
		expect.falsy(Logbook.describe(cfg, book.Entries[2]).detail:find("at "))
		-- A stored count can never be more than the flights flown.
		expect.equal(Logbook.clean(cfg, { Flights = 3, Night = 99 }).Night, 3)
		expect.equal(Logbook.clean(cfg, { Flights = 3 }).Night, 0)
	end)

	t.test("a plane is bought with coins, once, and becomes the one flown", function()
		local book = Logbook.new()
		local six = cfg.Planes[2]
		expect.equal(book.Plane, "four")
		local ok, why = Logbook.buy(cfg, book, "six")
		expect.falsy(ok)
		expect.truthy(why:find("more coins"))
		expect.equal(book.Plane, "four")
		book.Coins = six.Price + 25
		expect.truthy(Logbook.buy(cfg, book, "six"))
		expect.equal(book.Coins, 25)
		expect.equal(book.Plane, "six")
		expect.equal(#book.Planes, 2)
		book.Coins = six.Price
		expect.falsy(Logbook.buy(cfg, book, "six"))
		expect.equal(book.Coins, six.Price)
		expect.falsy(Logbook.buy(cfg, book, "jumbo"))
		expect.falsy(Logbook.buy(cfg, book, 6))
	end)

	t.test("only a plane the pilot owns can be chosen", function()
		local book = Logbook.new()
		expect.falsy(Logbook.choose(cfg, book, "six"))
		expect.equal(book.Plane, "four")
		book.Coins = 10000
		Logbook.buy(cfg, book, "six")
		expect.truthy(Logbook.choose(cfg, book, "four"))
		expect.equal(book.Plane, "four")
		expect.truthy(Logbook.choose(cfg, book, "six"))
		expect.falsy(Logbook.choose(cfg, book, nil))
	end)

	t.test("stored planes are checked on the way in", function()
		local book = Logbook.clean(cfg, { Coins = 5, Planes = { "six", "six", "jumbo", 4 }, Plane = "six" })
		expect.equal(#book.Planes, 2)
		expect.equal(book.Plane, "six")
		-- Flying a plane that is not owned falls back to the starter.
		local cheat = Logbook.clean(cfg, { Planes = {}, Plane = "six" })
		expect.equal(cheat.Plane, "four")
		expect.equal(#cheat.Planes, 1)
		-- A logbook saved before there were planes still loads.
		local old = Logbook.clean(cfg, { Coins = 40, Flights = 2 })
		expect.equal(old.Plane, "four")
		expect.equal(old.Coins, 40)
	end)

	t.test("a bought plane is kept between sessions", function()
		local store = { data = {} }
		function store:GetAsync(key) return self.data[key] end
		function store:UpdateAsync(key, callback)
			local http = game:GetService("HttpService")
			self.data[key] = http:JSONDecode(http:JSONEncode((callback(self.data[key]))))
		end
		local first = Profiles.new(cfg, Logbook, store)
		first:load(9)
		expect.equal(first:plane(9, "six", false), nil)
		expect.equal(first:plane(9, "six", true), nil)
		first:grant(9, cfg.Planes[2].Price)
		local book = first:plane(9, "six", false)
		expect.equal(book.Coins, 0)
		expect.equal(book.Plane, "six")
		expect.truthy(first:plane(9, "four", true))
		first:release(9)

		local second = Profiles.new(cfg, Logbook, store)
		local again = second:load(9)
		expect.equal(again.Plane, "four")
		expect.equal(#again.Planes, 2)
		expect.equal(second:plane(12345, "four", true), nil)
	end)

	t.test("coins granted to a pilot who has left are in their logbook when they come back", function()
		local store = { data = {} }
		function store:GetAsync(key) return self.data[key] end
		function store:UpdateAsync(key, callback)
			local http = game:GetService("HttpService")
			local value = callback(self.data[key])
			if value ~= nil then
				self.data[key] = http:JSONDecode(http:JSONEncode(value))
			end
		end
		local profiles = Profiles.new(cfg, Logbook, store)
		profiles:load(9)
		profiles:grant(9, 100)
		profiles:release(9)
		profiles:grant(9, 60) -- saved before: goes into the store
		expect.equal(store.data[Profiles.key(9)].Coins, 160)
		expect.equal(profiles:load(9).Coins, 160)
		profiles:grant(77, 60) -- never saved: kept until they load here
		expect.equal(store.data[Profiles.key(77)], nil)
		expect.equal(profiles:load(77).Coins, 60)
		expect.equal(profiles:load(77).Coins, 60)
		-- With no store at all, the coins still wait for the pilot.
		local offline = Profiles.new(cfg, Logbook, nil)
		offline:grant(5, 60)
		offline:grant(5, 60)
		expect.equal(offline:load(5).Coins, 120)
	end)

	t.test("a big group flown in the six-seater is accepted", function()
		local four = { { Name = "Biscuit", Mood = "playful", Calm = 1 }, { Name = "Clover", Mood = "playful", Calm = 1 }, { Name = "Pepper", Mood = "playful", Calm = 1 }, { Name = "Juniper", Mood = "playful", Calm = 1 }, { Name = "Olive", Mood = "playful", Calm = 1 } }
		local entry = Logbook.cleanEntry(cfg, flight({ Reason = "overcrowded", Animals = four, Payout = 1e9 }))
		expect.equal(#entry.Animals, 4)
		expect.equal(entry.Payout, Logbook.maxPayout(cfg, Logbook.reasonNamed(cfg, "overcrowded")))
	end)

	t.test("news of a flight arrives after the next flight", function()
		local book = Logbook.new()
		Logbook.record(cfg, book, flight(), 1000)
		expect.equal(#Logbook.hear(cfg, book, false), 0)
		expect.equal(#Logbook.describe(cfg, book.Entries[1]).news, 0)
		Logbook.record(cfg, book, flight({ Reason = "medical", Animals = { { Name = "Olive", Mood = "scared", Calm = 1 } } }), 2000)
		local fresh = Logbook.hear(cfg, book, false)
		expect.equal(#fresh, 1)
		expect.equal(fresh[1], 1000)
		expect.falsy(book.Entries[1].Heard)
		expect.truthy(book.Entries[2].Heard)
		-- Heard once, never announced again.
		expect.equal(#Logbook.hear(cfg, book, false), 0)
		local words = Logbook.describe(cfg, book.Entries[2])
		expect.equal(#words.news, 2)
		expect.truthy(words.news[1]:find("Biscuit"))
		expect.truthy(words.news[1]:find("Gull Harbor"))
	end)

	t.test("every kind of flight has news, and it never changes", function()
		for _, reason in cfg.Reasons do
			for when = 1, 6 do
				local entry = Logbook.cleanEntry(cfg, flight({ Reason = reason.Key, When = when }))
				local line = Logbook.news(cfg, entry, entry.Animals[1])
				expect.truthy(line:find("Biscuit"))
				expect.truthy(line:find("Gull Harbor"))
				expect.falsy(line:find("{"))
				expect.equal(line, Logbook.news(cfg, entry, entry.Animals[1]))
			end
		end
		local diverted = Logbook.cleanEntry(cfg, flight({ Delivered = false, To = "Diversion" }))
		expect.truthy(Logbook.news(cfg, diverted, diverted.Animals[1]):find("Another pilot"))
	end)

	t.test("a pilot who comes back hears about every earlier flight, and it is kept", function()
		local store = { data = {}, writes = 0 }
		function store:GetAsync(key) return self.data[key] end
		function store:UpdateAsync(key, callback)
			self.data[key] = game:GetService("HttpService"):JSONDecode(game:GetService("HttpService"):JSONEncode((callback(self.data[key]))))
			self.writes += 1
		end
		local first = Profiles.new(cfg, Logbook, store)
		local _, _, none = first:load(8)
		expect.equal(#none, 0)
		local _, fresh = first:record(8, flight(), 1000)
		expect.equal(#fresh, 0)
		first:release(8)

		local second = Profiles.new(cfg, Logbook, store)
		local book, _, news = second:load(8)
		expect.equal(#news, 1)
		expect.truthy(book.Entries[1].Heard)
		second:release(8)

		local third = Profiles.new(cfg, Logbook, store)
		local again, _, nothing = third:load(8)
		expect.equal(#nothing, 0)
		expect.truthy(again.Entries[1].Heard)
	end)

	t.test("a logbook is saved and comes back in a later session", function()
		local store = fakeStore(false)
		local first = Profiles.new(cfg, Logbook, store)
		local book, stored = first:load(42)
		expect.truthy(stored)
		expect.equal(book.Flights, 0)
		expect.truthy(first:record(42, flight(), 1000))
		expect.truthy(first:release(42))
		expect.equal(store.writes, 1)
		-- The key and the user IDs let Roblox delete this player's data on request.
		expect.equal(Profiles.key(42), "User_42")
		expect.equal(store.userIds["User_42"][1], 42)

		local second = Profiles.new(cfg, Logbook, store)
		local again = second:load(42)
		expect.equal(again.Coins, 130)
		expect.equal(again.Flights, 1)
		expect.equal(again.Entries[1].Animals[1].Name, "Biscuit")
		-- Another pilot starts with their own empty logbook.
		expect.equal(second:load(43).Coins, 0)
	end)

	t.test("an unchanged logbook is not written again", function()
		local store = fakeStore(false)
		local profiles = Profiles.new(cfg, Logbook, store)
		profiles:load(1)
		expect.truthy(profiles:save(1))
		expect.equal(store.writes, 0)
	end)

	t.test("refuses flights reported too close together", function()
		local profiles = Profiles.new(cfg, Logbook, fakeStore(false))
		profiles:load(1)
		expect.truthy(profiles:record(1, flight(), 1000))
		expect.falsy(profiles:record(1, flight(), 1000 + cfg.Logbook.MinSecondsBetween - 1))
		expect.truthy(profiles:record(1, flight(), 1000 + cfg.Logbook.MinSecondsBetween))
		expect.equal(profiles:load(1).Flights, 2)
		expect.falsy(profiles:record(99, flight(), 5000))
	end)

	t.test("without working storage the logbook still works for the session", function()
		for _, store in { fakeStore(true), false } do
			local profiles = Profiles.new(cfg, Logbook, store or nil)
			local book, stored = profiles:load(7)
			expect.falsy(stored)
			expect.truthy(profiles:record(7, flight(), 1000))
			expect.equal(book.Coins, 130)
			expect.falsy(profiles:save(7))
		end
	end)

	-- If the store cannot be read, writing would replace a saved logbook with an empty one.
	t.test("a failed load never overwrites what is stored", function()
		local store = fakeStore(false)
		store.data["User_5"] = { Coins = 900, Flights = 9, Animals = 9, Relaxed = 0, Entries = {} }
		local real = store.GetAsync
		store.GetAsync = function()
			error("storage is down")
		end
		local profiles = Profiles.new(cfg, Logbook, store)
		profiles:load(5)
		profiles:record(5, flight(), 1000)
		expect.falsy(profiles:release(5))
		store.GetAsync = real
		expect.equal(store.data["User_5"].Coins, 900)
		expect.equal(store.writes, 0)
	end)
end
