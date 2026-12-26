-- The first-flight guide: a small card under the minimap that walks a new pilot
-- through one rescue, a step at a time. It follows what the pilot is doing rather
-- than making them wait, shows only until the first flight is in the logbook, and
-- can be skipped. After it come a few one-line tips.
-- In Studio this lives at ReplicatedStorage.RescueFlight.Client.Coach.

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)
local FlightModel = require(script.Parent.Parent.FlightModel)
local new, THEME = Ui.new, Ui.THEME

local Coach = {}

-- ctx holds what never changes (the HUD's parts, the plane's state); live holds what
-- does (the mission, the logbook, the requests on the board).
function Coach.new(ctx, live)
	local gui, map, boardPanel, actButton = ctx.gui, ctx.map, ctx.boardPanel, ctx.actButton
	local hudScale, statusText, stripsByName, player, state = ctx.hudScale, ctx.statusText, ctx.stripsByName, ctx.player, ctx.state
	local coach = {}

	local card = new("Frame", {
		Name = "Coach",
		Position = UDim2.fromOffset(16, 56 + map.Size.Y.Offset + 8),
		Size = UDim2.fromOffset(150, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = THEME.Panel,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 6,
	}, gui)
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, card)
	new("UIStroke", { Color = THEME.Gold, Thickness = 1.5, Transparency = 0.3 }, card)
	new("UIPadding", { PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, card)
	new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, card)
	local function coachLine(order, font, size, color)
		return new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = font,
			TextSize = size,
			TextColor3 = color,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "",
			LayoutOrder = order,
			ZIndex = 7,
		}, card)
	end
	local coachTitle = coachLine(1, Enum.Font.GothamBold, 11, THEME.Gold)
	local coachText = coachLine(2, Enum.Font.GothamMedium, 13, Color3.new(1, 1, 1))
	local coachSkip = new("TextButton", {
		Name = "Skip",
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Color3.fromRGB(170, 182, 204),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Skip the guide",
		LayoutOrder = 3,
		ZIndex = 7,
	}, card)
	-- off: skipped, or finished. latched: the guided flight is under way, so stay with it
	-- to the end. shown: the words on the card now. tips: the one-line tips already given.
	local coachState = { off = false, latched = false, shown = nil, steps = 6, tips = {}, tip = nil, tipUntil = 0 }
	coachSkip.Activated:Connect(function()
		if coachState.tip then
			coachState.tipUntil = 0 -- "Got it"
		else
			coachState.off = true
		end
	end)
	-- A gold outline that pulses round whatever the guide is talking about.
	coachState.glow = new("Frame", {
		Name = "CoachGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 10, 1, 10),
		BackgroundTransparency = 1,
		Active = false,
		Visible = false,
		ZIndex = 30,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 16) }, coachState.glow)
	new("UIStroke", { Color = THEME.Gold, Thickness = 3 }, coachState.glow)

	-- Which step the pilot is on, and what to say about it.
	coachState.step = function()
		if coachState.off or not live.logbookLoaded or (live.logbook.Flights > 0 and not coachState.latched) then
			return nil
		end
		local request = live.mission.request
		if live.mission.phase == "board" then
			if live.logbook.Flights > 0 then
				coachState.off = true
				return nil
			end
			if #live.requests == 1 then
				return 1, "Welcome, pilot. Dispatch has an easy first job for you. Choose the card to accept it.", "card"
			end
			return 1, "Welcome, pilot. Dispatch has animals that need a flight. Read the cards and choose one to accept.", "card"
		elseif not request then
			return nil
		end
		coachState.latched = true
		if live.mission.done then
			return coachState.steps + 1, "Well done. That flight is in your logbook. Coins buy bigger planes in the Hangar."
		end
		local input = UserInputService.PreferredInput
		local outbound = live.mission.phase == "outbound"
		local goal = stripsByName[if outbound then request.Pickup else request.Dropoff]
		if state.mode == "parked" then
			if outbound and state.strip == request.Pickup then
				return 5, "Press Load animals. They will hop aboard.", "act"
			end
			local steer = if input == Enum.PreferredInput.Touch
				then "drag anywhere on the screen"
				elseif input == Enum.PreferredInput.Gamepad then "use the left stick"
				else "use W A S D or the arrow keys"
			return if outbound then 2 else 6, string.format("Press Take off for %s. To steer, %s.", goal.Town, steer), "act"
		elseif FlightModel.flatDistance(goal.Center, state.pos) < 1300 then
			return if outbound then 4 else 6, string.format("To land at %s, come down low and fly through the gates to the runway. The plane sets down by itself. Lined up means a smooth landing.", goal.Town)
		elseif outbound then
			return 3, string.format("Follow the gold marker to %s. The fuel bar is your range, and storms drain it faster.", goal.Town)
		end
		return 6, string.format("Fly gently to %s: animals settle in smooth air. If one is scared, press Treat.", goal.Town)
	end

	-- After the guided flight, a few one-line tips, each given once, the first time it is
	-- of use, to pilots with only a handful of flights.
	coachState.pick = function()
		local now = os.clock()
		if coachState.tip and now < coachState.tipUntil then
			return coachState.tip
		end
		coachState.tip = nil
		if not live.logbookLoaded or live.logbook.Flights > 3 or not live.mission.request or live.mission.done then
			return nil
		end
		local input = UserInputService.PreferredInput
		local function how(touch, pad, keys)
			return if input == Enum.PreferredInput.Touch then touch elseif input == Enum.PreferredInput.Gamepad then pad else keys
		end
		local seen = coachState.tips
		local id, text
		if not seen.treat and state.mode == "flying" and live.mission.treats > 0 then
			for _, animal in live.mission.aboard do
				if live.mission.calm[animal.Name] < 0.5 then
					id, text = "treat", string.format("%s is scared. %s to give a treat.", animal.Name, how("Tap Treat", "Press Y", "Press T"))
					break
				end
			end
		end
		if not id and live.logbook.Flights >= 1 then
			if not seen.tanks and state.mode == "parked" then
				id, text = "tanks", how("Tap Tanks", "Press B", "Press F") .. " to carry less fuel on a short hop: the plane flies faster, with less to spare for a storm."
			elseif not seen.cockpit and state.mode == "flying" then
				id, text = "cockpit", how("Tap Cockpit", "Press D-pad up", "Press V") .. " to fly from the pilot's seat."
			elseif not seen.height and state.mode == "flying" and live.logbook.Flights >= 2 then
				id, text = "height", string.format("The wind is stronger higher up: climb when it is behind you, stay low against it. Above %d, ice builds on the wings.", ctx.Config.Icing.Level)
			end
		end
		if not id then
			return nil
		end
		seen[id] = true
		coachState.tip, coachState.tipUntil = text, now + 9
		return text
	end

	coach.card = card
	live.coachCard = card -- the HUD keeps its floating labels out from behind it
	function coach.update()
		local step, text, target = coachState.step()
		local tip = nil
		if not step then
			tip = coachState.pick()
			text = tip
		end
		-- Nothing to say, or the logbook is open over where the card would be.
		card.Visible = text ~= nil and not (ctx.covered and ctx.covered())
		-- The outline goes round the request board, or the button the step is about.
		local glowOn = if target == "card" then boardPanel elseif target == "act" and actButton.Visible then actButton else nil
		if coachState.glow.Parent ~= glowOn then
			coachState.glow.Parent = glowOn
			-- Inside the board's edge, which clips; outside a button's.
			coachState.glow.Size = if glowOn == boardPanel then UDim2.new(1, -6, 1, -6) else UDim2.new(1, 10, 1, 10)
		end
		coachState.glow.Visible = glowOn ~= nil
		if glowOn and not GuiService.ReducedMotionEnabled then
			coachState.glow.UIStroke.Transparency = 0.3 + 0.35 * math.sin(os.clock() * 5)
		end
		if not text then
			if coachState.shown then
				coachState.shown = nil
				player:SetAttribute("CoachStep", 0)
				player:SetAttribute("CoachTip", "")
			end
			return
		end
		-- Narrow beside the request board, wider once the view is clear. It sits under the
		-- minimap, except on a short screen, where the message line runs through there: then
		-- it goes under the status lines on the right.
		local width = if live.mission.phase == "board" then 150 else 250
		if card.Size.X.Offset ~= width then
			card.Size = UDim2.fromOffset(width, 0)
		end
		local short = live.mission.phase ~= "board" and workspace.CurrentCamera.ViewportSize.Y / hudScale.Scale < 560
		local position = if short
			-- TextBounds is in screen pixels. With animals aboard the Treat button is in that
			-- corner, so the card keeps to the left of it.
			then UDim2.new(1, if #live.mission.aboard > 0 then -156 else -16, 0, 56 + math.ceil(statusText.TextBounds.Y / hudScale.Scale) + 10)
			else UDim2.fromOffset(16, 56 + map.Size.Y.Offset + 8)
		if card.Position ~= position then
			card.AnchorPoint = Vector2.new(if short then 1 else 0, 0)
			card.Position = position
		end
		if coachState.shown ~= text then
			coachState.shown = text
			coachTitle.Text = if tip
				then "TIP"
				elseif step > coachState.steps then "FIRST FLIGHT: DONE"
				else string.format("FIRST FLIGHT: %d OF %d", step, coachState.steps)
			coachText.Text = text
			coachSkip.Text = if tip then "Got it" else "Skip the guide"
			coachSkip.Visible = tip ~= nil or step <= coachState.steps
			player:SetAttribute("CoachStep", step or 0)
			player:SetAttribute("CoachTip", tip or "")
		end
	end

	return coach
end

return Coach
