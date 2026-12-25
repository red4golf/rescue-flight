-- Other pilots: tells the server where this pilot's plane is, and draws the planes the
-- server says the others are flying, with a name over each and a dot on the minimap.
-- The planes are only pictures: nothing can be hit.
-- Pilots talk by callouts: one of a few set things to say, chosen from a menu, shown
-- to everyone with a ping on the map. And a small panel says who is carrying what on
-- the jobs the pilots share.
-- In Studio this lives at ReplicatedStorage.RescueFlight.Client.Others.

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)
local PlaneModels = require(script.Parent.Parent.PlaneModels)
local new, THEME = Ui.new, Ui.THEME

local Others = {}

-- ctx: Config, world (the folder to build in), meshes (the planes' meshes, if any),
-- remote (the Pose event), map (the minimap), mapPoint (a place on it), and worldLabel
-- and removeWorldLabel (the HUD's labels pinned to places in the world).
-- For callouts and the panel: gui (the HUD), context (the input actions), callRemote,
-- jobsRemote, say (the HUD's message line), sounds, player, state (this pilot's
-- plane), blocked (true while something else is shown under the minimap). live holds
-- what changes: the mission.
function Others.new(ctx, live)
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
		ctx.removeWorldLabel(pilot.name)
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
			-- The name is one of the HUD's own labels, kept over the plane.
			local label = ctx.worldLabel(where.Position, 2500, Color3.fromRGB(190, 235, 255))
			label.label.TextSize = 14
			label.label.Text = tostring(name)
			label.height = 20
			local dot = new("Frame", {
				Name = "OtherPilot",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(7, 7),
				BackgroundColor3 = Color3.fromRGB(150, 220, 255),
				BorderSizePixel = 0,
				ZIndex = 6,
			}, ctx.map)
			new("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
			pilot = { parts = {}, name = label, pilotName = tostring(name), dot = dot, shown = where, from = where }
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
			pilot.name.position = shown.Position + Vector3.new(0, 9 * Config.PlaneScale, 0)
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

	-----------------------------------------------------------------------
	-- Callouts and pings
	-----------------------------------------------------------------------
	local callouts = Config.Team.Callouts
	local gold = THEME.Gold
	local pings = {}
	local under = UDim2.fromOffset(16, 56 + ctx.map.Size.Y.Offset + 8) -- under the minimap

	local function ping(name, index, where)
		local text = callouts[index]
		if not text or typeof(where) ~= "Vector3" then
			return
		end
		ctx.say(string.format("%s: %s", name, text), 5)
		ctx.player:SetAttribute("Callout", name .. ": " .. text)
		ctx.sounds.play("Click", 0.35, 1.3)
		local ring = new("Frame", {
			Name = "Ping",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = ctx.mapPoint(where),
			Size = UDim2.fromOffset(8, 8),
			BackgroundTransparency = 1,
			ZIndex = 7,
		}, ctx.map)
		new("UICorner", { CornerRadius = UDim.new(1, 0) }, ring)
		local stroke = new("UIStroke", { Color = gold, Thickness = 2 }, ring)
		local label = ctx.worldLabel(where + Vector3.new(0, 26, 0), 8000, gold)
		label.label.TextSize = 14
		label.label.Text = text
		label.height = 20
		table.insert(pings, { ring = ring, stroke = stroke, label = label, at = os.clock() })
	end

	ctx.callRemote.OnClientEvent:Connect(function(_, name, index, where)
		ping(tostring(name), index, where)
	end)

	local callButton = new("TextButton", {
		Name = "CallButton",
		Text = "Call",
		Position = UDim2.fromOffset(16, 56 + ctx.map.Size.Y.Offset - 28),
		Size = UDim2.fromOffset(58, 28),
		BackgroundColor3 = Color3.fromRGB(60, 96, 150),
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		Visible = false,
		ZIndex = 8,
	}, ctx.gui)
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, callButton)
	Ui.styleButton(callButton)
	local menu = new("Frame", {
		Name = "CallMenu",
		Position = under,
		Size = UDim2.fromOffset(190, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = THEME.Panel,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 9,
	}, ctx.gui)
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, menu)
	new("UIStroke", { Color = gold, Thickness = 1.5, Transparency = 0.3 }, menu)
	new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, menu)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, menu)
	local lastCall = -math.huge
	local choices = {}

	-- Says one of the callouts to the other pilots.
	function others.call(index)
		menu.Visible = false
		local now = os.clock()
		if not callouts[index] or now - lastCall < Config.Team.CalloutEvery then
			return false
		end
		lastCall = now
		ctx.callRemote:FireServer(index)
		ping("You", index, ctx.state.pos)
		return true
	end
	local keyboard = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	for index, text in callouts do
		local choice = new("TextButton", {
			Name = "Callout" .. index,
			Text = if keyboard then string.format("%d  %s", index, text) else text,
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundColor3 = Color3.fromRGB(52, 62, 84),
			TextColor3 = Color3.new(1, 1, 1),
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			LayoutOrder = index,
			ZIndex = 10,
		}, menu)
		new("UICorner", { CornerRadius = UDim.new(0, 7) }, choice)
		Ui.styleButton(choice)
		choice.Activated:Connect(function()
			others.call(index)
		end)
		choices[index] = choice
		-- A number key picks it while the menu is open.
		local key = ctx.context:FindFirstChild("Call" .. index)
		if key then
			key.Pressed:Connect(function()
				if menu.Visible then
					others.call(index)
				end
			end)
		end
	end
	local function toggleMenu()
		if not callButton.Visible then
			return
		end
		menu.Visible = not menu.Visible
		ctx.sounds.play("Click", 0.35)
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = if menu.Visible then choices[1] else nil
		end
	end
	local callAction = ctx.context:FindFirstChild("Call")
	if callAction then
		callAction:WaitForChild("TouchBinding").UIButton = callButton
		callAction.Pressed:Connect(toggleMenu)
	else
		callButton.Activated:Connect(toggleMenu)
	end
	-- Test hook: DebugCall makes that callout.
	ctx.player:GetAttributeChangedSignal("DebugCall"):Connect(function()
		local index = ctx.player:GetAttribute("DebugCall")
		if type(index) == "number" then
			others.call(index)
		end
	end)

	-----------------------------------------------------------------------
	-- The shared jobs: who is carrying what
	-----------------------------------------------------------------------
	local panel = new("TextLabel", {
		Name = "TeamPanel",
		Position = under,
		Size = UDim2.fromOffset(200, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = THEME.Panel,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Color3.fromRGB(226, 232, 244),
		TextWrapped = true,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = "",
		Visible = false,
		ZIndex = 5,
	}, ctx.gui)
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
	new("UIStroke", { Color = Config.Team.Color, Thickness = 1.5, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, panel)
	new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, panel)

	local function town(name)
		for _, strip in Config.Strips do
			if strip.Name == name then
				return strip.Town
			end
		end
		return tostring(name)
	end
	local function who(load)
		return if load.Pilot == ctx.player.UserId then "you" else tostring(load.Name)
	end
	local function listed(names)
		if #names <= 1 then
			return names[1] or ""
		end
		return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
	end
	-- What the panel says about the open jobs.
	local function describe(jobs)
		local lines = {}
		for _, job in jobs do
			local legs = #job.Stops - 1
			if job.Kind == "relay" then
				local names = {}
				for name in job.Moods do
					table.insert(names, name)
				end
				table.sort(names)
				table.insert(lines, string.format("<b>RELAY</b>  %s to %s", listed(names), town(job.Stops[#job.Stops])))
				local reached = true -- whether the animals have got as far as this leg
				for leg = 1, legs do
					local status
					for _, load in job.Loads do
						if load.Leg == leg then
							status = "with " .. who(load)
						end
					end
					if not status then
						if #(job.Waiting[leg] or {}) > 0 then
							status = "waiting at " .. town(job.Stops[leg])
						elseif reached then
							status = "done"
						else
							status = "not yet"
						end
					end
					reached = reached and status == "done"
					table.insert(lines, string.format("Leg %d to %s: %s", leg, town(job.Stops[leg + 1]), status))
				end
			else
				table.insert(lines, string.format("<b>ALL PILOTS HELP</b>  %s to %s", town(job.Stops[1]), town(job.Stops[#job.Stops])))
				table.insert(lines, string.format("%d of %d safe, %d waiting", job.Delivered, job.Total, #(job.Waiting[1] or {})))
				local carrying = {}
				for _, load in job.Loads do
					table.insert(carrying, string.format("%s (%d)", who(load), #load.Names))
				end
				if #carrying > 0 then
					table.insert(lines, "In the air: " .. listed(carrying))
				end
			end
		end
		return table.concat(lines, "\n")
	end

	local jobsText = ""
	local function wanted()
		local request = live.mission.request
		return (next(pilots) ~= nil or (request ~= nil and request.Team ~= nil)) and live.mission.phase ~= "board"
	end
	-- Asks the server now and then, while there is anyone to share with.
	task.spawn(function()
		while true do
			if wanted() then
				local ok, jobs = pcall(function()
					return ctx.jobsRemote:InvokeServer()
				end)
				if ok and type(jobs) == "table" then
					jobsText = describe(jobs)
				end
			end
			task.wait(4)
		end
	end)

	-- Each frame, after others.update.
	function others.updateTalk()
		local now = os.clock()
		for index = #pings, 1, -1 do
			local entry = pings[index]
			local age = now - entry.at
			if age > Config.Team.PingSeconds then
				entry.ring:Destroy()
				ctx.removeWorldLabel(entry.label)
				table.remove(pings, index)
			else
				local beat = (age * 1.1) % 1
				local size = 8 + 26 * beat
				entry.ring.Size = UDim2.fromOffset(size, size)
				entry.stroke.Transparency = beat
			end
		end
		callButton.Visible = next(pilots) ~= nil
		if not callButton.Visible then
			menu.Visible = false
		end
		local show = jobsText ~= "" and wanted() and not menu.Visible and not ctx.blocked()
		panel.Visible = show
		if show and panel.Text ~= jobsText then
			panel.Text = jobsText
		end
		local shownText = if show then jobsText else ""
		if ctx.player:GetAttribute("TeamPanel") ~= shownText then
			ctx.player:SetAttribute("TeamPanel", shownText)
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
