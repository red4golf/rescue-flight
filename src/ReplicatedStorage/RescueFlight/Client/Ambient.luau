-- Life around the airfields: the beacon, flags, gulls, and the rescue van. All but the
-- van stay still for players with reduced motion on.
-- In Studio this lives at ReplicatedStorage.RescueFlight.Client.Ambient.

local GuiService = game:GetService("GuiService")

local Ui = require(script.Parent.Ui)
local FlightModel = require(script.Parent.Parent.FlightModel)
local new = Ui.new

local Ambient = {}

function Ambient.new(Config, world, greyBox)
	local ambient = {}
	local beacons, flags, vans = {}, {}, {}
	for _, strip in Config.Strips do
		local airfield = greyBox:WaitForChild(strip.Name):FindFirstChild("Airfield")
		if airfield then
			for _, item in airfield:GetChildren() do
				if item.Name == "BeaconLamp" and item:GetAttribute("Pivot") then
					table.insert(beacons, item)
				elseif item.Name == "Flag" and item:GetAttribute("Pivot") then
					table.insert(flags, { part = item, band = item:FindFirstChild("FlagBand"), phase = strip.Yaw * 3 })
				elseif item.Name == "Van" and item:GetAttribute("Home") and item:GetAttribute("Away") then
					local home = item:GetAttribute("Home")
					local parts, offsets = {}, {}
					for _, piece in item:GetChildren() do
						if piece:IsA("BasePart") then
							table.insert(parts, piece)
							table.insert(offsets, home:ToObjectSpace(piece.CFrame))
						end
					end
					table.insert(vans, { strip = strip, home = home, away = item:GetAttribute("Away"), parts = parts, offsets = offsets, at = 1, shown = 1 })
				end
			end
		end
	end

	-- A few gulls wheeling over the water off the end of the home strip.
	local gulls = {}
	local home = Config.Strips[1]
	local gullColor = Color3.fromRGB(245, 245, 240)
	for index = 1, 5 do
		local gull = { radius = 60 + index * 14, height = 48 + index * 5, speed = 0.22 + index * 0.03, phase = index * 1.3, parts = {} }
		for piece, size in { Vector3.new(0.9, 0.7, 2.6), Vector3.new(3.2, 0.15, 1.1), Vector3.new(3.2, 0.15, 1.1) } do
			gull.parts[piece] = new("Part", {
				Name = "Gull",
				Size = size,
				Color = if piece == 1 then gullColor else Color3.fromRGB(200, 204, 210),
				Material = Enum.Material.SmoothPlastic,
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			}, world)
		end
		table.insert(gulls, gull)
	end
	local gullCentre = home.Center - FlightModel.right(home.Yaw) * 230 + FlightModel.forward(home.Yaw) * 120

	local moved, targets = {}, {}
	function ambient.update(dt, state, mission, weather)
		local now = os.clock()
		local still = GuiService.ReducedMotionEnabled
		table.clear(moved)
		table.clear(targets)
		if not still then
			for _, lamp in beacons do
				table.insert(moved, lamp)
				table.insert(targets, lamp:GetAttribute("Pivot") * CFrame.Angles(0, now * 2.2, 0))
			end
			-- A flag streams downwind from its pole, hangs in a calm, and ripples.
			local wind = weather.wind
			local strength = math.clamp(wind.Magnitude / 16, 0, 1)
			local along = if wind.Magnitude > 0.5 then wind.Unit else Vector3.xAxis
			for _, flag in flags do
				local pivot = flag.part:GetAttribute("Pivot")
				local ripple = math.sin(now * 5 + flag.phase) * 0.18 * (0.3 + strength)
				local level = CFrame.lookAt(pivot, pivot + along) * CFrame.Angles(0, math.rad(90) + ripple, 0)
				local at = level * CFrame.Angles(0, 0, -math.rad(72 * (1 - strength))) * CFrame.new(flag.part.Size.X / 2, 0, 0)
				table.insert(moved, flag.part)
				table.insert(targets, at)
				if flag.band then
					table.insert(moved, flag.band)
					table.insert(targets, at)
				end
			end
			for _, gull in gulls do
				local angle = now * gull.speed + gull.phase
				local centre = gullCentre + Vector3.new(math.cos(angle) * gull.radius, gull.height + math.sin(now * 0.4 + gull.phase) * 4, math.sin(angle) * gull.radius)
				local heading = Vector3.new(-math.sin(angle), 0, math.cos(angle))
				local body = CFrame.lookAt(centre, centre + heading) * CFrame.Angles(0, 0, -0.35)
				local flap = math.sin(now * 6 + gull.phase) * 0.55
				table.insert(moved, gull.parts[1])
				table.insert(targets, body)
				for side = -1, 1, 2 do
					table.insert(moved, gull.parts[if side < 0 then 2 else 3])
					table.insert(targets, body * CFrame.new(side * 0.4, 0.2, 0) * CFrame.Angles(0, 0, side * flap) * CFrame.new(side * 1.6, 0, 0))
				end
			end
		end
		-- The rescue van waits up the apron while animals are on their way to its strip,
		-- and drives down to the shelter as the plane comes in with them.
		local request = mission.request
		for _, van in vans do
			local coming = request ~= nil and mission.phase == "deliver" and request.Dropoff == van.strip.Name and state.mode == "flying"
			local far = FlightModel.flatDistance(state.pos, van.strip.Center)
			if coming and far > 1500 then
				van.at = 0 -- too far off to be seen moving
			elseif not coming or far < 900 then
				van.at = math.min(1, van.at + dt / 5)
			end
			local eased = if still then math.round(van.at) else van.at * van.at * (3 - 2 * van.at)
			if eased ~= van.shown then
				van.shown = eased
				local where = van.away:Lerp(van.home, eased)
				for index, piece in van.parts do
					table.insert(moved, piece)
					table.insert(targets, where * van.offsets[index])
				end
			end
		end
		if #moved > 0 then
			workspace:BulkMoveTo(moved, targets, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
	return ambient
end

return Ambient
