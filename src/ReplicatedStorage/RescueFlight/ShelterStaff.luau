-- The person who works at each airfield's animal shelter: a figure built from simple
-- parts, and the poses that move it. In Studio this lives at
-- ReplicatedStorage.RescueFlight.ShelterStaff.
-- The figure stands with its feet at its root, facing along -Z, and is 5.4 studs tall
-- before scaling. Its right side is +X.

local ShelterStaff = {}

local rgb = Color3.fromRGB

-- One look for the shelter worker at each strip, by the strip's Name.
ShelterStaff.Looks = {
	Home = { Skin = rgb(236, 188, 150), Hair = rgb(92, 58, 36), Vest = rgb(70, 150, 85), Shirt = rgb(240, 236, 226), Legs = rgb(54, 70, 104), Cap = false },
	Remote = { Skin = rgb(160, 110, 78), Hair = rgb(34, 30, 30), Vest = rgb(196, 92, 48), Shirt = rgb(232, 222, 200), Legs = rgb(70, 62, 52), Cap = true },
	Diversion = { Skin = rgb(206, 158, 118), Hair = rgb(196, 150, 70), Vest = rgb(60, 130, 160), Shirt = rgb(244, 244, 240), Legs = rgb(60, 60, 68), Cap = false },
	Seal = { Skin = rgb(120, 84, 60), Hair = rgb(24, 22, 22), Vest = rgb(210, 80, 120), Shirt = rgb(246, 240, 232), Legs = rgb(46, 56, 80), Cap = true },
	Cedar = { Skin = rgb(232, 190, 156), Hair = rgb(150, 70, 36), Vest = rgb(120, 96, 170), Shirt = rgb(226, 220, 204), Legs = rgb(80, 66, 54), Cap = false },
	Drift = { Skin = rgb(180, 132, 94), Hair = rgb(230, 226, 220), Vest = rgb(226, 178, 60), Shirt = rgb(240, 244, 246), Legs = rgb(56, 76, 96), Cap = false },
	-- The people an animal is flown to.
	Adopter = { Skin = rgb(222, 170, 130), Hair = rgb(60, 40, 30), Vest = rgb(214, 170, 60), Shirt = rgb(214, 170, 60), Legs = rgb(60, 84, 130), Cap = false },
	Child = { Skin = rgb(230, 182, 142), Hair = rgb(150, 90, 40), Vest = rgb(220, 90, 90), Shirt = rgb(250, 240, 230), Legs = rgb(70, 100, 150), Cap = false },
	Vet = { Skin = rgb(150, 104, 74), Hair = rgb(30, 26, 26), Vest = rgb(246, 248, 250), Shirt = rgb(246, 248, 250), Legs = rgb(60, 150, 150), Cap = false },
	Foster = { Skin = rgb(240, 196, 160), Hair = rgb(190, 190, 196), Vest = rgb(130, 96, 160), Shirt = rgb(236, 226, 240), Legs = rgb(84, 76, 70), Cap = false },
	Volunteer = { Skin = rgb(190, 140, 100), Hair = rgb(46, 36, 30), Vest = rgb(240, 150, 40), Shirt = rgb(250, 246, 236), Legs = rgb(50, 60, 84), Cap = true },
}

-- Who waits at the drop-off for each kind of request, by the reason's Key. Look names
-- one of the Looks, Scale is against the shelter worker's size, and Label is the sign
-- over their head: %s is the animals' names. They stand Along the row of animals, in
-- animal spacings past the last one (close enough to reach it), and Out toward the
-- runway, in studs, which keeps them in front of the shelter's van.
ShelterStaff.Waiting = {
	adoption = { { Look = "Adopter", Scale = 1, Along = 0.65, Out = 4, Label = "%s's new family" }, { Look = "Child", Scale = 0.62, Along = 1.15, Out = 7 } },
	medical = { { Look = "Vet", Scale = 1, Along = 0.65, Out = 4, Label = "The vet" } },
	disaster = { { Look = "Foster", Scale = 1, Along = 0.65, Out = 4, Label = "Foster carer" } },
	overcrowded = { { Look = "Volunteer", Scale = 1, Along = 0.65, Out = 4, Label = "Rescue volunteer" } },
}

-- Each part: Name, Joint (the part of the body it moves with), Size, and Offset from
-- that joint.
local SHAPES = {
	{ Name = "LegLeft", Joint = "LegL", Size = Vector3.new(0.85, 1.7, 0.85), Offset = CFrame.new(0, -0.85, 0), Color = "Legs" },
	{ Name = "LegRight", Joint = "LegR", Size = Vector3.new(0.85, 1.7, 0.85), Offset = CFrame.new(0, -0.85, 0), Color = "Legs" },
	{ Name = "ShoeLeft", Joint = "LegL", Size = Vector3.new(0.9, 0.35, 1.15), Offset = CFrame.new(0, -1.83, -0.12), Color = "Shoe" },
	{ Name = "ShoeRight", Joint = "LegR", Size = Vector3.new(0.9, 0.35, 1.15), Offset = CFrame.new(0, -1.83, -0.12), Color = "Shoe" },
	{ Name = "Torso", Joint = "Body", Size = Vector3.new(2, 2, 1.05), Offset = CFrame.new(0, 1, 0), Color = "Vest", Shadow = true },
	{ Name = "Badge", Joint = "Body", Size = Vector3.new(0.45, 0.45, 0.06), Offset = CFrame.new(0.5, 1.45, -0.54), Color = "White" },
	{ Name = "SleeveLeft", Joint = "ArmL", Size = Vector3.new(0.8, 1.1, 0.8), Offset = CFrame.new(0, -0.45, 0), Color = "Shirt" },
	{ Name = "SleeveRight", Joint = "ArmR", Size = Vector3.new(0.8, 1.1, 0.8), Offset = CFrame.new(0, -0.45, 0), Color = "Shirt" },
	{ Name = "HandLeft", Joint = "ArmL", Size = Vector3.new(0.7, 0.9, 0.7), Offset = CFrame.new(0, -1.45, 0), Color = "Skin" },
	{ Name = "HandRight", Joint = "ArmR", Size = Vector3.new(0.7, 0.9, 0.7), Offset = CFrame.new(0, -1.45, 0), Color = "Skin" },
	{ Name = "Head", Joint = "Head", Size = Vector3.new(1.35, 1.35, 1.35), Offset = CFrame.new(0, 0, 0), Color = "Skin" },
	{ Name = "Hair", Joint = "Head", Size = Vector3.new(1.47, 0.5, 1.47), Offset = CFrame.new(0, 0.55, 0.02), Color = "Hair" },
	{ Name = "HairBack", Joint = "Head", Size = Vector3.new(1.47, 0.9, 0.3), Offset = CFrame.new(0, 0.1, 0.6), Color = "Hair" },
	{ Name = "EyeLeft", Joint = "Head", Size = Vector3.new(0.18, 0.28, 0.06), Offset = CFrame.new(-0.3, 0.08, -0.67), Color = "Dark" },
	{ Name = "EyeRight", Joint = "Head", Size = Vector3.new(0.18, 0.28, 0.06), Offset = CFrame.new(0.3, 0.08, -0.67), Color = "Dark" },
	{ Name = "Smile", Joint = "Head", Size = Vector3.new(0.5, 0.1, 0.06), Offset = CFrame.new(0, -0.32, -0.67), Color = "Dark" },
	{ Name = "CapBrim", Joint = "Head", Size = Vector3.new(1.3, 0.12, 0.7), Offset = CFrame.new(0, 0.42, -0.95), Color = "Vest", CapOnly = true },
	{ Name = "CapCrown", Joint = "Head", Size = Vector3.new(1.5, 0.3, 1.5), Offset = CFrame.new(0, 0.75, 0.02), Color = "Vest", CapOnly = true },
}

local FIXED = { Shoe = rgb(48, 44, 44), White = rgb(245, 245, 240), Dark = rgb(40, 34, 34) }

-- Builds the figure with the look named `stripName` (a strip's worker, or one of the
-- others) under `parent`. Returns what `pose` needs.
function ShelterStaff.build(parent, stripName, scale)
	local look = ShelterStaff.Looks[stripName] or ShelterStaff.Looks.Home
	local model = Instance.new("Model")
	model.Name = "ShelterStaff" .. stripName
	local parts = {}
	for _, shape in SHAPES do
		if not shape.CapOnly or look.Cap then
			local part = Instance.new("Part")
			part.Name = shape.Name
			part.Size = shape.Size * scale
			part.Color = FIXED[shape.Color] or look[shape.Color]
			part.Material = Enum.Material.SmoothPlastic
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = shape.Shadow == true
			part.Parent = model
			table.insert(parts, {
				part = part,
				joint = shape.Joint,
				offset = CFrame.new(shape.Offset.Position * scale),
			})
		end
	end
	model.Parent = parent
	return { model = model, parts = parts, scale = scale }
end

-- Moves the figure. `root` is where its feet are and which way it faces. Angles are in
-- radians and every one may be left out:
--   Lean: bends forward at the waist. Rise: studs off the ground, before scaling.
--   ArmL, ArmR: swings that arm forward and up (pi is straight overhead).
--   ArmLOut, ArmROut: swings it out to its own side.
--   LegL, LegR: swings that leg forward.
--   HeadTurn: looks to the figure's left. HeadTilt: tips the head to its right.
function ShelterStaff.pose(figure, root, pose)
	local s = figure.scale
	local base = root * CFrame.new(0, (pose.Rise or 0) * s, 0)
	local hips = base * CFrame.new(0, 2 * s, 0)
	local body = hips * CFrame.Angles(-(pose.Lean or 0), 0, 0)
	local joints = {
		Body = body,
		LegL = hips * CFrame.new(-0.5 * s, 0, 0) * CFrame.Angles(pose.LegL or 0, 0, 0),
		LegR = hips * CFrame.new(0.5 * s, 0, 0) * CFrame.Angles(pose.LegR or 0, 0, 0),
		ArmL = body * CFrame.new(-1.42 * s, 1.85 * s, 0) * CFrame.Angles(pose.ArmL or 0, 0, -(pose.ArmLOut or 0)),
		ArmR = body * CFrame.new(1.42 * s, 1.85 * s, 0) * CFrame.Angles(pose.ArmR or 0, 0, pose.ArmROut or 0),
		Head = body * CFrame.new(0, 2.72 * s, 0) * CFrame.Angles(0, pose.HeadTurn or 0, -(pose.HeadTilt or 0)),
	}
	for _, entry in figure.parts do
		entry.part.CFrame = joints[entry.joint] * entry.offset
	end
end

return ShelterStaff
