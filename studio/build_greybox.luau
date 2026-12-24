-- Builds the grey-box map and input bindings in the open place.
-- Run it in Studio's command bar (or through the Studio connection) in Edit mode.
-- Safe to run again: it replaces Workspace.GreyBox and ReplicatedStorage.Inputs.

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
			local frame = CFrame.lookAt(centre, centre + fwd)
			local bars = {
				{ Vector3.new(120, 3, 3), CFrame.new(0, 35, 0) },
				{ Vector3.new(120, 3, 3), CFrame.new(0, -35, 0) },
				{ Vector3.new(3, 70, 3), CFrame.new(60, 0, 0) },
				{ Vector3.new(3, 70, 3), CFrame.new(-60, 0, 0) },
			}
			for _, bar in bars do
				part(folder, {
					Name = "Gate",
					Size = bar[1],
					CFrame = frame * bar[2],
					Color = gateColors[strip.Name] or Color3.new(1, 1, 1),
					Material = Enum.Material.Neon,
					Transparency = 0.2,
				})
			end
		end
	end
	task.wait()
end

-- Storm cell
part(root, {
	Name = "Storm",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(400, Config.Storm.Radius * 2, Config.Storm.Radius * 2),
	CFrame = CFrame.new(Config.Storm.Center + Vector3.new(0, 200, 0)) * CFrame.Angles(0, 0, math.pi / 2),
	Color = Color3.fromRGB(50, 50, 60),
	Transparency = 0.5,
})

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

inputs.Parent = ReplicatedStorage

-- No walking character in this prototype, and the whole map must be loaded.
Players.CharacterAutoLoads = false
local streamingOk = pcall(function()
	workspace.StreamingEnabled = false
end)

return string.format("Built %d parts. Streaming disabled: %s", count, tostring(streamingOk))
