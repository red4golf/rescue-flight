-- Other pilots: tells the server where this pilot's plane is, and draws the planes the
-- server says the others are flying, with a name over each and a dot on the minimap.
-- The planes are only pictures: nothing can be hit.
-- In Studio this lives at ReplicatedStorage.RescueFlight.Client.Others.

local Ui = require(script.Parent.Ui)
local PlaneModels = require(script.Parent.Parent.PlaneModels)
local new = Ui.new

local Others = {}

-- ctx: Config, world (the folder to build in), meshes (the planes' meshes, if any),
-- remote (the Pose event), map (the minimap) and mapPoint (a place on it).
function Others.new(ctx)
	local Config, world, remote = ctx.Config, ctx.world, ctx.remote
	local others = {}
	local pilots = {} -- by user id
	local sendAt = 0
	local propAngle = 0

	local function forget(userId)
		local pilot = pilots[userId]
		if not pilot then
			return
		end
		for _, entry in pilot.parts do
			entry.part:Destroy()
		end
		pilot.anchor:Destroy()
		pilot.dot:Destroy()
		pilots[userId] = nil
	end

	local function build(pilot, key)
		for _, entry in pilot.parts do
			entry.part:Destroy()
		end
		pilot.key = key
		pilot.parts = PlaneModels.build(key, world, ctx.meshes, Config.PlaneScale)
	end

	remote.OnClientEvent:Connect(function(userId, name, where, key)
		if typeof(where) ~= "CFrame" or not PlaneModels.Shapes[key] then
			return
		end
		local pilot = pilots[userId]
		if not pilot then
			-- The name hangs from a part of its own, so it does not tilt with the plane.
			local anchor = new("Part", {
				Name = "OtherPilot",
				Size = Vector3.one,
				Transparency = 1,
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CFrame = where,
			}, world)
			local board = new("BillboardGui", {
				Size = UDim2.fromOffset(180, 22),
				StudsOffset = Vector3.new(0, 13 * Config.PlaneScale, 0),
				AlwaysOnTop = true,
				MaxDistance = 2500,
			}, anchor)
			new("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Font = Enum.Font.GothamBold,
				TextSize = 14,
				TextColor3 = Color3.fromRGB(190, 235, 255),
				TextStrokeTransparency = 0.4,
				Text = tostring(name),
			}, board)
			local dot = new("Frame", {
				Name = "OtherPilot",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(7, 7),
				BackgroundColor3 = Color3.fromRGB(150, 220, 255),
				BorderSizePixel = 0,
				ZIndex = 6,
			}, ctx.map)
			new("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
			pilot = { parts = {}, anchor = anchor, dot = dot, shown = where, from = where }
			pilots[userId] = pilot
		end
		if pilot.key ~= key then
			build(pilot, key)
		end
		pilot.from = pilot.shown
		pilot.to = where
		pilot.at = os.clock()
	end)

	-- Each frame: `where` is this pilot's plane, sent on a few times a second.
	function others.update(dt, where, key)
		local now = os.clock()
		if now >= sendAt then
			sendAt = now + 1 / Config.Team.PoseRate
			remote:FireServer(where, key)
		end
		propAngle = (propAngle + 28 * dt) % (2 * math.pi)
		for userId, pilot in pilots do
			if now - pilot.at > Config.Team.PoseTimeout then
				forget(userId)
				continue
			end
			-- Glide from where the plane was shown to where it was last said to be, over
			-- a little longer than the gap between two reports.
			local shown = pilot.from:Lerp(pilot.to, math.min(1, (now - pilot.at) * Config.Team.PoseRate * 0.8))
			pilot.shown = shown
			pilot.anchor.CFrame = CFrame.new(shown.Position)
			pilot.dot.Position = ctx.mapPoint(shown.Position)
			for _, entry in pilot.parts do
				if entry.spin then
					entry.part.CFrame = shown * entry.offset * CFrame.Angles(0, 0, propAngle)
					entry.part.Transparency = 0.75
				elseif entry.disc then
					entry.part.CFrame = shown * entry.offset
					entry.part.Transparency = 0.78
				else
					entry.part.CFrame = shown * entry.offset
				end
			end
		end
	end

	-- How many other pilots' planes are on show: for tests.
	function others.count()
		local count = 0
		for _ in pilots do
			count += 1
		end
		return count
	end

	return others
end

return Others
