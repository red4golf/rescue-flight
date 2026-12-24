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
	FuelCapacity = 66,
	BoostBurn = 2.2, -- fuel per second while boosting (cruise is 1)
	RefuelRate = 30,

	-- Weather
	Wind = Vector3.new(6, 0, -10), -- tailwind outbound, headwind home
	Storm = {
		Center = Vector3.new(250, 0, -1800),
		Radius = 550,
		SpeedFactor = 0.65,
		BurnFactor = 2,
	},

	-- Landing assist
	GateDistances = { 400, 750, 1100 }, -- from the runway threshold
	CaptureDistance = 400, -- assist takes over inside the last gate
	CaptureHalfWidth = 90,
	CaptureMaxAlt = 170,
	CaptureMaxAngle = math.rad(40),
	SmoothHalfWidth = 30, -- inside these at capture counts as a smooth landing
	SmoothMaxAngle = math.rad(15),

	-- Payout
	BasePayout = 100,
	RoughLandingPenalty = 20,
	TimeBonusMax = 50,
	TimeBonusPar = 150, -- seconds; the bonus shrinks to zero at this time
	FuelOutPayoutWithCargo = 40,
	FuelOutPayoutEmpty = 10,
	CargoCount = 3,

	-- Map. Yaw 0 faces -Z; the first strip is home.
	Strips = {
		{ Name = "Home", Label = "H", Center = Vector3.new(0, 0, 0), Yaw = 0, Length = 400, Width = 60 },
		{ Name = "Remote", Label = "R", Center = Vector3.new(600, 0, -3600), Yaw = math.rad(25), Length = 400, Width = 60 },
		{ Name = "Diversion", Label = "D", Center = Vector3.new(-1100, 0, -1500), Yaw = math.rad(90), Length = 400, Width = 60 },
	},
	MapBounds = { MinX = -1900, MaxX = 1900, MinZ = -4300, MaxZ = 700 },
}

return Config
