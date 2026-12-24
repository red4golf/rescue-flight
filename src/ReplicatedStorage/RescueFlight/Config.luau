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
	GroundY = 5.5, -- plane height when parked on a runway
	GlideSpeed = 60,

	-- Fuel
	FuelCapacity = 72,
	BoostBurn = 2.2, -- fuel per second while boosting (cruise is 1)
	RefuelRate = 30,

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

	-- Landing assist
	GateDistances = { 400, 750, 1100 }, -- from the runway threshold
	GateClearance = 800, -- no gate is built this close to another strip
	CaptureDistance = 400, -- assist takes over inside the last gate
	CaptureHalfWidth = 90,
	CaptureMaxAlt = 170,
	CaptureMaxAngle = math.rad(40),
	SmoothHalfWidth = 30, -- inside these at capture counts as a smooth landing
	SmoothMaxAngle = math.rad(15),

	-- Payout
	BasePayout = 100,
	RoughLandingPenalty = 20,
	TimeBonusMax = 80,
	TimeBonusPar = 180, -- seconds; the bonus shrinks to zero at this time
	FuelOutPayoutWithCargo = 40,
	FuelOutPayoutEmpty = 10,
	CargoCount = 3,
	-- An animal is drawn as a model when ReplicatedStorage.RescueFlight.AnimalModels (kept
	-- in the place file) has one named after its Kind; otherwise it waits in a crate.
	-- Name an animal here to put it on every mission, to judge its model; nil picks at random.
	FeaturedAnimal = nil,
	ReunionSeconds = 4, -- the animals are shown at the strip this long before the result panel
	AnimalModelScale = 1.6, -- larger than life, to read from the cockpit camera
	AnimalSmallScreenScale = 1.4, -- and this much larger again on a phone-sized screen
	Animals = {
		{ Name = "Biscuit", Kind = "beagle" },
		{ Name = "Pepper", Kind = "tabby cat" },
		{ Name = "Clover", Kind = "rabbit" },
		{ Name = "Moose", Kind = "labrador" },
		{ Name = "Juniper", Kind = "kitten" },
		{ Name = "Scout", Kind = "collie" },
		{ Name = "Olive", Kind = "terrier" },
		{ Name = "Smokey", Kind = "grey cat" },
		{ Name = "Hazel", Kind = "spaniel" },
		{ Name = "Tucker", Kind = "puppy" },
	},

	-- Sound. Placeholder Creator Store audio; an empty id leaves that sound out.
	Sounds = {
		Engine = "rbxassetid://8907185231",
		Storm = "rbxassetid://9125742262",
	},

	-- Map. Yaw 0 faces -Z; the first strip is home.
	Strips = {
		{ Name = "Home", Label = "H", Center = Vector3.new(0, 0, 0), Yaw = 0, Length = 400, Width = 60 },
		{ Name = "Remote", Label = "R", Center = Vector3.new(600, 0, -3600), Yaw = math.rad(25), Length = 400, Width = 60 },
		{ Name = "Diversion", Label = "D", Center = Vector3.new(-1100, 0, -1500), Yaw = math.rad(30), Length = 400, Width = 60 },
	},
	MapBounds = { MinX = -1900, MaxX = 1900, MinZ = -4300, MaxZ = 700 },
}

return Config
