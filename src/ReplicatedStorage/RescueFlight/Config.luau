-- Tunable numbers for the grey-box flight prototype.
-- Fuel is measured in seconds of cruise flight in clear air.

local Config = {
	-- Flight
	CruiseSpeed = 80, -- studs per second
	BoostSpeed = 125,
	SpeedResponse = 1.5,
	TurnRate = math.rad(50), -- per second at full stick
	ClimbRate = 30,
	MinAlt = 25,
	MaxAlt = 300,
	-- Planes are drawn PlaneScale times the size they are modelled at, so that they
	-- stand right against the people at the airfields. A model's wheels reach 2.9 below
	-- its centre and the paving is 2.6 above a strip, which gives GroundY.
	PlaneScale = 1.6,
	GroundY = 2.6 + 2.9 * 1.6, -- plane height when parked on a runway
	GlideSpeed = 60,

	-- Fuel
	FuelCapacity = 72,
	BoostBurn = 2.2, -- fuel per second while boosting (cruise is 1)
	RefuelRate = 30,
	-- How full the pilot may ask for the tanks at a strip, fullest first.
	FuelLevels = { 1, 0.75, 0.5 },

	-- Weather. Each mission rolls a storm front: a row of overlapping cells across the
	-- route, thin where two cells meet. The wind is a tailwind outbound, a headwind home.
	Storm = {
		SpeedFactor = 0.8,
		BurnFactor = 2.5,
	},
	Weather = {
		CellCount = 5,
		CellRadius = 400,
		SpacingMin = 560, -- between cell centres; under 800 leaves a neck, not a gap
		SpacingMax = 860,
		WestEndMin = -550, -- x of the westernmost cell centre
		WestEndMax = -250,
		FrontZMin = -2300,
		FrontZMax = -1950,
		ZJitter = 120,
		HeadwindMin = 14, -- on the way home
		HeadwindMax = 18,
		CrosswindMax = 6,
	},

	-- The time of day a board's flights are flown at: the afternoon, sunset or night.
	-- It changes how the flight looks and nothing else. A pilot not yet rated for night
	-- flying (Ratings), or with fewer than AfterFlights flights in the logbook, always
	-- flies by day; after that each board
	-- draws one of Times, by Chance. Title is added to the board's heading, and Logged
	-- is how the logbook says it.
	Daylight = {
		AfterFlights = 2,
		-- Apron lamps shine only at airfields within this many studs of the plane, and
		-- nearer still on a phone or tablet, which has less to spare for lights.
		LampRange = 2500,
		LampRangeTouch = 900,
		Times = {
			{ Key = "day", Title = "", Logged = "", Chance = 55 },
			{ Key = "dusk", Title = ", this evening", Logged = "at sunset", Chance = 25 },
			{ Key = "night", Title = ", tonight", Logged = "at night", Chance = 20 },
		},
	},

	-- Height. Above WindAloft.From the wind picks up, until at WindAloft.To it blows
	-- (1 + Gain) times as hard: worth climbing for with the wind behind, and worth
	-- staying low against it. But above Icing.Level ice builds on the wings (in
	-- BuildSeconds, StormBuild times as fast inside a storm) and melts again below it (in
	-- MeltSeconds). Ice takes up to SpeedLoss of the plane's speed and adds up to BurnGain
	-- to its fuel burn; past HeavyAbove the plane cannot hold its height, and sinks at up
	-- to SinkRate until it is down in warmer air.
	WindAloft = { From = 120, To = 300, Gain = 1 },
	Icing = { Level = 210, BuildSeconds = 14, StormBuild = 2, MeltSeconds = 7, SpeedLoss = 0.3, BurnGain = 0.6, HeavyAbove = 0.8, SinkRate = 14 },

	-- Landing assist
	GateDistances = { 400, 750, 1100 }, -- from the runway threshold
	GateClearance = 800, -- no gate is built this close to another strip
	CaptureDistance = 400, -- assist takes over inside the last gate
	CaptureLastChance = 150, -- a plane not yet lined up is left alone until this close, to give the pilot time
	CaptureHalfWidth = 90,
	CaptureMaxAlt = 170,
	CaptureMaxAngle = math.rad(40),
	SmoothHalfWidth = 30, -- inside these at capture counts as a smooth landing
	SmoothMaxAngle = math.rad(15),

	-- Requests. Dispatch offers RequestCount at a time. Each has a reason, which sets
	-- how many animals travel and what it pays: Base coins, plus a bonus of BonusRate
	-- coins for each second under par, up to BonusMax. Par is the route's cruise time
	-- times ParFactor. StormBurn, where set, replaces Storm.BurnFactor for that flight.
	-- MaxTrips is how many loads the request may need; each trip after the first adds
	-- ExtraTripPay. ScaredChance is how likely each animal is to start out scared.
	RequestCount = 3,
	-- The longest hop, pickup to drop-off, that one pilot is asked to fly with animals
	-- aboard. Towns farther apart than this are joined by a relay (Team).
	MaxLeg = 3800,
	-- A pilot not yet rated for longer routes (Ratings) is asked for hops no longer than this.
	ShortLeg = 3000,
	ParFactor = 2,
	ExtraTripPay = 40,
	Reasons = {
		{ Key = "overcrowded", Label = "SHELTER IS FULL", Color = Color3.fromRGB(60, 120, 180), MinAnimals = 2, MaxAnimals = 3, BigAnimals = 4, Base = 100, BonusMax = 80, BonusRate = 1, MaxTrips = 2, ScaredChance = 0.5 },
		{ Key = "disaster", Label = "FLOOD EVACUATION", Color = Color3.fromRGB(200, 95, 50), MinAnimals = 3, MaxAnimals = 3, BigAnimals = 4, Base = 140, BonusMax = 80, BonusRate = 1, StormBurn = 3.2, MaxTrips = 2, ScaredChance = 0.8 },
		{ Key = "medical", Label = "NEEDS A VET", Color = Color3.fromRGB(185, 65, 110), MinAnimals = 1, MaxAnimals = 1, Base = 80, BonusMax = 160, BonusRate = 2, MaxTrips = 1, ScaredChance = 0.6 },
		{ Key = "adoption", Label = "ADOPTION", Color = Color3.fromRGB(70, 150, 85), MinAnimals = 1, MaxAnimals = 2, Base = 110, BonusMax = 30, BonusRate = 1, MaxTrips = 1, ScaredChance = 0.3 },
	},

	-- The planes, cheapest first; every pilot starts with the first. Spaces is how many
	-- medium dog crates fit with the back seats out. Payload is what it lifts with full
	-- tanks, pilot included. Each pound of animal and crate aboard makes the fuel go
	-- BurnPerPound faster and the plane SpeedPerPound slower. Fuel is weight too:
	-- FuelWeight is what full tanks weigh, so a plane fuelled light is faster, burns
	-- less and can lift that much more, and every plane gets lighter as it flies. The
	-- figures follow real aircraft of each class; the names are made up.
	--   four: a four-seat single. Two crates never reach its weight limit, so what
	--     weight costs is range.
	--   six: a six-seat single with a wide cargo door. BigRequests lets dispatch offer
	--     it larger groups (a reason's BigAnimals), each animal beyond the usual most
	--     paying ExtraAnimalPay.
	--   twin: a six-seat twin with long-range tanks. The fastest, and the most room, but
	--     full tanks leave it little lift: a full cabin means leaving fuel behind.
	Planes = {
		{ Key = "four", Name = "Kestrel", About = "Four-seat single, back seats out.", Price = 0, Spaces = 2, Payload = 600, PilotWeight = 180, BurnPerPound = 0.0012, FuelWeight = 300, SpeedPerPound = 0.0008, CruiseSpeed = 80, BoostSpeed = 125 },
		{ Key = "six", Name = "Heron Six", About = "Six-seat single with a wide cargo door.", Price = 600, Spaces = 4, Payload = 950, PilotWeight = 180, BurnPerPound = 0.0008, FuelWeight = 500, SpeedPerPound = 0.0005, CruiseSpeed = 88, BoostSpeed = 135, BigRequests = true },
		{ Key = "twin", Name = "Osprey Twin", About = "Six-seat twin with long-range tanks. A full cabin means leaving fuel behind.", Price = 1500, Spaces = 6, Payload = 440, PilotWeight = 180, BurnPerPound = 0.0004, FuelWeight = 1100, SpeedPerPound = 0.0002, CruiseSpeed = 100, BoostSpeed = 150, BigRequests = true, Rating = "multi" },
	},
	ExtraAnimalPay = 20,

	-- Pilot ratings, lowest first; every pilot starts with the first. A rating is earned
	-- when the logbook shows this many Flights, Animals flown and Relaxed arrivals (one
	-- left out asks for none), and it is worked out from those totals each time, never
	-- stored. Each rating adds to what dispatch offers:
	--   Reasons     the reasons (by Key) it opens
	--   LongRoutes  hops up to MaxLeg, where a new pilot is held to ShortLeg
	--   Night       flights at sunset and at night (see Daylight)
	--   Storms      routes that run through the storm
	--   BigLoads    the larger groups, for a plane with BigRequests
	-- A plane with a Rating can only be bought by a pilot who holds it. Opens says what
	-- the rating adds, to follow "Now open:" and "Opens".
	Ratings = {
		{ Key = "student", Name = "Student Pilot", Opens = "adoptions and full shelters, on short routes in clear daylight", Reasons = { "adoption", "overcrowded" } },
		{ Key = "private", Name = "Private Pilot", Flights = 3, Opens = "night flights, longer routes and vet requests", Reasons = { "medical" }, LongRoutes = true, Night = true,
			Checkride = { Task = "a longer route, flown after dark", Reason = "adoption", Animals = 1, Night = true, Long = true } },
		{ Key = "instrument", Name = "Instrument Rating", Flights = 8, Relaxed = 6, Opens = "routes through the storm, and flood evacuations", Reasons = { "disaster" }, Storms = true,
			Checkride = { Task = "a route through the storm", Reason = "medical", Animals = 1, Storm = true, Scared = true } },
		{ Key = "commercial", Name = "Commercial Pilot", Flights = 15, Animals = 25, Opens = "larger groups, for a plane with the room", BigLoads = true,
			Checkride = { Task = "a bigger group than you have flown before", Reason = "overcrowded", Animals = 4 } },
		{ Key = "multi", Name = "Multi-Engine Rating", Flights = 24, Relaxed = 20, Opens = "the Osprey Twin, in the hangar",
			Checkride = { Task = "the long way, through the storm, after dark", Reason = "adoption", Animals = 2, Night = true, Storm = true, Long = true } },
	},
	-- Checkrides. When the logbook shows what the next rating asks for, the board offers
	-- that rating's checkride: one set request (its Checkride above: Reason and Animals,
	-- at Night, on a Long route, through the Storm, with a Scared animal). Delivering the
	-- animals earns the rating; anything else leaves the checkride on the board.
	Checkride = { Label = "CHECKRIDE", Color = Color3.fromRGB(176, 128, 28) },

	-- Team requests: jobs every pilot in the server shares (see TeamJobs on the server).
	-- A relay takes animals between two airfields by way of a third, a leg at a time; a big job is
	-- BigAnimals animals leaving one shelter, each pilot taking what their plane holds.
	-- Each load pays as a request for the job's reason, and when the last animal arrives
	-- every pilot who carried one gets Bonus coins. A load not reported back within
	-- ClaimSeconds goes back to wait. Planes of other pilots are sent PoseRate times a
	-- second and forgotten after PoseTimeout seconds of silence.
	Team = { Bonus = 60, ClaimSeconds = 900, BigAnimals = 7, RelayReason = "adoption", BigReason = "overcrowded", Color = Color3.fromRGB(150, 105, 200), PoseRate = 8, PoseTimeout = 3,
		-- What one pilot can say to the others: one of these, and nothing else. Each is
		-- shown with a ping on the map where the pilot is.
		Callouts = { "I'll take the next leg", "Storm ahead", "Clear skies here", "Need a hand with this one", "On my way", "Thank you!" },
		CalloutEvery = 3, -- seconds between one pilot's callouts
		PingSeconds = 8 },

	-- Temperament. A scared animal settles over SettleSeconds of clear air, gently flown;
	-- a storm unsettles any animal by StormUnsettle a second, and a rough landing by
	-- RoughLanding. Each one that arrives relaxed adds CareBonus coins.
	-- Handling runs from 0 (gentle) to 1 (thrown about): steering held past GentleSteer
	-- starts to count, boosting counts as at least BoostRough, and the client averages it
	-- over HandlingSeconds so a quick correction is not punished. Settling slows as
	-- handling rises to RoughAbove; past that the animals lose up to RoughUnsettle a second.
	-- Treats: the pilot carries Treats of them on each request; one lifts an animal by TreatCalm.
	-- Sickness: an animal below SickBelow may be sick at any time in the air (SickNervous a
	-- second); in a storm or under rough handling any unsettled animal may be (up to
	-- SickBumpy a second, less the calmer it is). Each one costs CleanupPenalty coins.
	Temperament = {
		SettleSeconds = 25,
		StormUnsettle = 0.04,
		RoughLanding = 0.3,
		CareBonus = 10,
		GentleSteer = 0.3,
		BoostRough = 0.25,
		HandlingSeconds = 1.5,
		RoughAbove = 0.5,
		RoughUnsettle = 0.08,
		Treats = 3,
		TreatCalm = 0.35,
		SickBelow = 0.25,
		SickNervous = 0.015,
		SickBumpy = 0.06,
		CleanupPenalty = 15,
	},

	-- Payout
	RoughLandingPenalty = 20,
	FuelOutPayoutWithCargo = 40,
	FuelOutPayoutEmpty = 10,
	-- An animal is drawn as a model when ReplicatedStorage.RescueFlight.AnimalModels (kept
	-- in the place file) has one named after its Kind; otherwise it waits in a crate.
	-- Name an animal here to put it on every board, to judge its model; nil picks at random.
	FeaturedAnimal = nil,
	ReunionSeconds = 8.5, -- the animals are shown at the strip this long before the result panel
	-- Where animals wait at a pickup, and gather after a delivery: a row in front of the
	-- airfield's animal shelter (studio/build_airports.luau). Right is studs to the right
	-- of the strip's heading, Back is studs back along the runway from its middle.
	ShelterRow = { Right = 64, Back = 1, Spacing = 9 },
	AnimalModelScale = 1.6, -- larger than life, to read from the air
	-- How tall each kind stands, in studs, once the plane is down beside them: sized
	-- against the people (an adult is about 9) and against each other, a little larger
	-- than life so the small ones can still be seen.
	AnimalHeights = { labrador = 6.2, collie = 6.2, spaniel = 5, beagle = 4.8, terrier = 4.2, ["tabby cat"] = 3.7, ["grey cat"] = 3.7, rabbit = 3.6, puppy = 3.3, kitten = 2.8 },
	AnimalNearRange = 420, -- within this far of their strip, and low, the plane is beside them
	StaffScale = 1.7, -- the shelter worker is drawn larger than life too, to stand beside them
	AnimalSmallScreenScale = 1.4, -- and this much larger again on a phone-sized screen
	-- Space is in medium dog crates; Weight is in pounds with the crate.
	Animals = {
		{ Name = "Biscuit", Kind = "beagle", Space = 1, Weight = 50 },
		{ Name = "Pepper", Kind = "tabby cat", Space = 0.5, Weight = 25 },
		{ Name = "Clover", Kind = "rabbit", Space = 0.5, Weight = 15 },
		{ Name = "Moose", Kind = "labrador", Space = 2, Weight = 110 },
		{ Name = "Juniper", Kind = "kitten", Space = 0.5, Weight = 12 },
		{ Name = "Scout", Kind = "collie", Space = 2, Weight = 100 },
		{ Name = "Olive", Kind = "terrier", Space = 1, Weight = 40 },
		{ Name = "Smokey", Kind = "grey cat", Space = 0.5, Weight = 25 },
		{ Name = "Hazel", Kind = "spaniel", Space = 1, Weight = 55 },
		{ Name = "Tucker", Kind = "puppy", Space = 0.5, Weight = 22 },
		-- Team animals travel only on the requests that pilots share, so that no animal
		-- is ever on a pilot's own board and on a shared one at once.
		{ Name = "Maple", Kind = "labrador", Space = 2, Weight = 110, Team = true },
		{ Name = "Finn", Kind = "collie", Space = 2, Weight = 100, Team = true },
		{ Name = "Daisy", Kind = "beagle", Space = 1, Weight = 50, Team = true },
		{ Name = "Rusty", Kind = "terrier", Space = 1, Weight = 40, Team = true },
		{ Name = "Willow", Kind = "spaniel", Space = 1, Weight = 55, Team = true },
		{ Name = "Mittens", Kind = "tabby cat", Space = 0.5, Weight = 25, Team = true },
		{ Name = "Ash", Kind = "grey cat", Space = 0.5, Weight = 25, Team = true },
		{ Name = "Thumper", Kind = "rabbit", Space = 0.5, Weight = 15, Team = true },
		{ Name = "Pip", Kind = "puppy", Space = 0.5, Weight = 22, Team = true },
		{ Name = "Poppy", Kind = "kitten", Space = 0.5, Weight = 12, Team = true },
	},

	-- Sound. Placeholder Creator Store audio; an empty id leaves that sound out.
	Sounds = {
		Engine = "rbxassetid://8907185231",
		Storm = "rbxassetid://9125742262",
		-- One-shot effects, from Roblox's licensed library (Pro Sound Effects, Roblox).
		Touchdown = "rbxassetid://9126103903", -- tyres chirp as the wheels meet the runway
		Coins = "rbxassetid://9125726243", -- while the payout counts up
		Chime = "rbxassetid://9126073064", -- when the count finishes
		Click = "rbxassetid://15675059323", -- a panel opening, a request accepted
		-- Animal voices, played as each one hops out of the plane: the takes in
		-- assets/sounds, uploaded to the owner's Roblox account. Each animal uses one of
		-- its kind's takes (see Voices); empty a take's id to leave it out.
		Bark1 = "rbxassetid://75274221465943",
		Bark2 = "rbxassetid://104349112881479",
		Bark3 = "rbxassetid://123561186955602",
		Bark4 = "rbxassetid://122129483895744",
		Meow1 = "rbxassetid://119330166320312",
		Meow2 = "rbxassetid://140144994451183",
	},
	-- How many takes of each voice there are in Sounds.
	Voices = { Bark = 4, Meow = 2 },

	-- Map. Yaw 0 faces -Z; the first strip is where the pilot starts. Name is the key
	-- used in code; Town is what the player reads, and Label marks it on the minimap.
	Strips = {
		{ Name = "Home", Town = "Gull Harbor", Label = "G", Center = Vector3.new(0, 0, 0), Yaw = 0, Length = 400, Width = 60 },
		{ Name = "Remote", Town = "Pine Ridge", Label = "P", Center = Vector3.new(600, 0, -3600), Yaw = math.rad(25), Length = 400, Width = 60 },
		{ Name = "Diversion", Town = "Otter Creek", Label = "O", Center = Vector3.new(-1100, 0, -1500), Yaw = math.rad(30), Length = 400, Width = 60 },
		-- Three more: one south of where the storm front lies, two north of it. Each is
		-- far enough from the front (Weather) that no storm ever sits on its runway.
		{ Name = "Seal", Town = "Seal Rock", Label = "S", Center = Vector3.new(1700, 0, -800), Yaw = math.rad(75), Length = 400, Width = 60 },
		{ Name = "Cedar", Town = "Cedar Bay", Label = "C", Center = Vector3.new(-1300, 0, -3500), Yaw = 0, Length = 400, Width = 60 },
		{ Name = "Drift", Town = "Driftwood Key", Label = "D", Center = Vector3.new(1900, 0, -3600), Yaw = math.rad(-20), Length = 400, Width = 60 },
	},
	-- The logbook keeps the newest MaxEntries flights in full; totals remember the rest.
	-- The server refuses flights reported less than MinSecondsBetween apart.
	-- News of what became of the animals on a flight arrives once the pilot has flown
	-- NewsAfterFlights more flights, or the next time they come back to play.
	Logbook = { MaxEntries = 40, MinSecondsBetween = 20, NewsAfterFlights = 1, StoreName = "RescueFlightPilots" },

	MapBounds = { MinX = -2400, MaxX = 2400, MinZ = -4600, MaxZ = 900 },
}

return Config
