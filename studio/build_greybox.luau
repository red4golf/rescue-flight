-- Builds the grey-box map and input bindings in the open place.
-- Run it in Studio's command bar (or through the Studio connection) in Edit mode.
-- Safe to run again: it replaces Workspace.GreyBox and ReplicatedStorage.Inputs.
-- Run build_terrain.luau after it: that replaces the flat sea, island discs, rocks and
-- slab clouds made here with terrain and a real sky.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

-- A clone avoids a stale cached copy of the module.
local Config = require(ReplicatedStorage.RescueFlight.Config:Clone())

local function forward(yaw)
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

-- Keep the template's baseplate and spawn out of the way rather than deleting them.
local parked = ServerStorage:FindFirstChild("OriginalTemplate")
if not parked then
	parked = Instance.new("Folder")
	parked.Name = "OriginalTemplate"
	parked.Parent = ServerStorage
end
for _, name in { "Baseplate", "SpawnLocation" } do
	local inst = workspace:FindFirstChild(name)
	if inst then
		inst.Parent = parked
	end
end

local old = workspace:FindFirstChild("GreyBox")
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = "GreyBox"

local count = 0
local function part(parent, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		p[key] = value
	end
	p.Parent = parent
	count += 1
	return p
end

-- Sea
local sea = Instance.new("Folder")
sea.Name = "Sea"
sea.Parent = root
for ix = -2, 1 do
	for iz = -3, 0 do
		part(sea, {
			Name = "Sea",
			Size = Vector3.new(2048, 2, 2048),
			Position = Vector3.new(ix * 2048 + 1024, -1, iz * 2048 + 1024),
			Color = Color3.fromRGB(70, 105, 140),
		})
	end
end

-- Strips with approach gates at both ends
local gateColors = {
	Home = Color3.fromRGB(90, 230, 120),
	Remote = Color3.fromRGB(255, 170, 60),
	Diversion = Color3.fromRGB(90, 200, 255),
	Seal = Color3.fromRGB(255, 120, 180),
	Cedar = Color3.fromRGB(180, 130, 255),
	Drift = Color3.fromRGB(235, 240, 255),
}
for _, strip in Config.Strips do
	local folder = Instance.new("Folder")
	folder.Name = strip.Name
	folder.Parent = root

	part(folder, {
		Name = "Island",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(3, 700, 700),
		CFrame = CFrame.new(strip.Center + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(120, 135, 110),
	})
	local runway = CFrame.new(strip.Center + Vector3.new(0, 2.3, 0)) * CFrame.Angles(0, strip.Yaw, 0)
	part(folder, {
		Name = "Runway",
		Size = Vector3.new(strip.Width, 0.6, strip.Length),
		CFrame = runway,
		Color = Color3.fromRGB(60, 60, 65),
	})
	part(folder, {
		Name = "Centreline",
		Size = Vector3.new(2, 0.7, strip.Length - 40),
		CFrame = runway,
		Color = Color3.fromRGB(235, 235, 235),
	})

	for _, sign in { 1, -1 } do
		local fwd = forward(strip.Yaw) * sign
		local threshold = strip.Center - fwd * (strip.Length / 2)
		for _, distance in Config.GateDistances do
			local centre = threshold - fwd * distance + Vector3.new(0, 20 + distance * 0.11, 0)
			-- Leave out a gate that would hang over another strip's airspace.
			local crowded = false
			for _, other in Config.Strips do
				local offset = (centre - other.Center) * Vector3.new(1, 0, 1)
				if other ~= strip and offset.Magnitude < Config.GateClearance then
					crowded = true
				end
			end
			if crowded then
				continue
			end
			local frame = CFrame.lookAt(centre, centre + fwd)
			local bars = {
				{ Vector3.new(120, 3, 3), CFrame.new(0, 35, 0) },
				{ Vector3.new(120, 3, 3), CFrame.new(0, -35, 0) },
				{ Vector3.new(3, 70, 3), CFrame.new(60, 0, 0) },
				{ Vector3.new(3, 70, 3), CFrame.new(-60, 0, 0) },
			}
			for _, bar in bars do
				local gate = part(folder, {
					Name = "Gate",
					Size = bar[1],
					CFrame = frame * bar[2],
					Color = gateColors[strip.Name] or Color3.new(1, 1, 1),
					Material = Enum.Material.Neon,
					Transparency = 0.2,
				})
				gate:SetAttribute("End", sign) -- which runway end this gate leads to
			end
		end
	end
	task.wait()
end

-- Scenery that gives a sense of speed: whitecaps on the sea, low rocks, clouds
-- overhead. The storm is not built here: the client rolls one for each mission.
local scenery = Instance.new("Folder")
scenery.Name = "Scenery"
scenery.Parent = root
local rng = Random.new(7)
local bounds = Config.MapBounds

local function scatter()
	return Vector3.new(rng:NextNumber(bounds.MinX - 500, bounds.MaxX + 500), 0, rng:NextNumber(bounds.MinZ - 300, bounds.MaxZ + 300))
end

local function clearOfStrips(pos, margin)
	for _, strip in Config.Strips do
		if (pos - strip.Center).Magnitude < margin then
			return false
		end
	end
	return true
end

for index = 1, 320 do
	local pos = scatter()
	if clearOfStrips(pos, 370) then
		part(scenery, {
			Name = "Whitecap",
			Size = Vector3.new(rng:NextNumber(18, 60), 0.3, rng:NextNumber(3, 6)),
			CFrame = CFrame.new(pos + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0),
			Color = Color3.fromRGB(205, 220, 232),
		})
	end
	if index % 80 == 0 then
		task.wait()
	end
end
for _ = 1, 45 do
	local pos = scatter()
	if clearOfStrips(pos, 520) then
		local width = rng:NextNumber(30, 90)
		local height = rng:NextNumber(6, 18) -- kept below the lowest flying height
		part(scenery, {
			Name = "Rock",
			Size = Vector3.new(width, height, width * rng:NextNumber(0.6, 1.2)),
			CFrame = CFrame.new(pos + Vector3.new(0, height / 2 - 1, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			Color = Color3.fromRGB(105, 105, 100),
		})
	end
end
for _ = 1, 45 do
	part(scenery, {
		Name = "Cloud", -- above the highest flying height
		Size = Vector3.new(rng:NextNumber(140, 280), rng:NextNumber(14, 26), rng:NextNumber(90, 170)),
		Position = scatter() + Vector3.new(0, rng:NextNumber(330, 420), 0),
		Color = Color3.new(1, 1, 1),
		Transparency = 0.35,
	})
end

root.Parent = workspace

-- Input bindings (Input Action System)
local inputs = ReplicatedStorage:FindFirstChild("Inputs")
if inputs then
	inputs:Destroy()
end
inputs = Instance.new("Folder")
inputs.Name = "Inputs"
local context = Instance.new("InputContext")
context.Name = "FlightContext"
context.Priority = 2000
context.Sink = true
context.Parent = inputs

local function action(name, actionType)
	local a = Instance.new("InputAction")
	a.Name = name
	a.Type = actionType
	a.Parent = context
	return a
end

local function binding(parent, name, props)
	local b = Instance.new("InputBinding")
	b.Name = name
	for key, value in props do
		b[key] = value
	end
	b.Parent = parent
end

local steer = action("Steer", Enum.InputActionType.Direction2D)
binding(steer, "KeyboardBinding", { Up = Enum.KeyCode.W, Down = Enum.KeyCode.S, Left = Enum.KeyCode.A, Right = Enum.KeyCode.D })
binding(steer, "ArrowBinding", { Up = Enum.KeyCode.Up, Down = Enum.KeyCode.Down, Left = Enum.KeyCode.Left, Right = Enum.KeyCode.Right })
binding(steer, "GamepadBinding", { KeyCode = Enum.KeyCode.Thumbstick1 })

local boost = action("Boost", Enum.InputActionType.Bool)
binding(boost, "KeyboardBinding", { KeyCode = Enum.KeyCode.LeftShift })
binding(boost, "SpaceBinding", { KeyCode = Enum.KeyCode.Space })
binding(boost, "GamepadBinding", { KeyCode = Enum.KeyCode.ButtonR2 })
binding(boost, "TouchBinding", {}) -- the client links this to the on-screen button

local act = action("Act", Enum.InputActionType.Bool)
binding(act, "KeyboardBinding", { KeyCode = Enum.KeyCode.E })
binding(act, "GamepadBinding", { KeyCode = Enum.KeyCode.ButtonX })
binding(act, "TouchBinding", {})

local treat = action("Treat", Enum.InputActionType.Bool)
binding(treat, "KeyboardBinding", { KeyCode = Enum.KeyCode.T })
binding(treat, "GamepadBinding", { KeyCode = Enum.KeyCode.ButtonY })
binding(treat, "TouchBinding", {})

local fuel = action("Fuel", Enum.InputActionType.Bool)
binding(fuel, "KeyboardBinding", { KeyCode = Enum.KeyCode.F })
binding(fuel, "GamepadBinding", { KeyCode = Enum.KeyCode.ButtonB })
binding(fuel, "TouchBinding", {})

local view = action("View", Enum.InputActionType.Bool)
binding(view, "KeyboardBinding", { KeyCode = Enum.KeyCode.V })
binding(view, "GamepadBinding", { KeyCode = Enum.KeyCode.DPadUp })
binding(view, "TouchBinding", {})

-- Looking back at the animals from the pilot's seat.
local look = action("Look", Enum.InputActionType.Bool)
binding(look, "KeyboardBinding", { KeyCode = Enum.KeyCode.R })
binding(look, "GamepadBinding", { KeyCode = Enum.KeyCode.DPadDown })
binding(look, "TouchBinding", {})

-- Callouts to other pilots: the menu, and a number key for each line in it.
local call = action("Call", Enum.InputActionType.Bool)
binding(call, "KeyboardBinding", { KeyCode = Enum.KeyCode.C })
binding(call, "GamepadBinding", { KeyCode = Enum.KeyCode.DPadLeft })
binding(call, "TouchBinding", {})
for index, key in { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six } do
	binding(action("Call" .. index, Enum.InputActionType.Bool), "KeyboardBinding", { KeyCode = key })
end

inputs.Parent = ReplicatedStorage

-- No walking character in this prototype, and the whole map must be loaded.
Players.CharacterAutoLoads = false
local streamingOk = pcall(function()
	workspace.StreamingEnabled = false
end)

return string.format("Built %d parts. Streaming disabled: %s", count, tostring(streamingOk))
