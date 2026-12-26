-- The pilot certificate: a card shown over the result panel when a flight earns the
-- pilot a new rating (see Ratings). It names the rating, the pilot and what is now
-- open, with a rising chime, and stays until the pilot continues.
-- In Studio this lives at ReplicatedStorage.RescueFlight.Client.Certificate.

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)
local new, THEME = Ui.new, Ui.THEME

local Certificate = {}

-- ctx: gui (the HUD layer), sounds (the client's Sounds), player.
function Certificate.new(ctx)
	local certificate = {}
	local showing = false

	local card = new("CanvasGroup", {
		Name = "Certificate",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(470, 280),
		BackgroundColor3 = Color3.fromRGB(24, 30, 46),
		BorderSizePixel = 0,
		Active = true,
		Visible = false,
		ZIndex = 30,
	}, ctx.gui)
	new("UICorner", { CornerRadius = UDim.new(0, 14) }, card)
	new("UIStroke", { Color = THEME.Gold, Thickness = 2.5 }, card)
	local scale = new("UIScale", { Scale = 1 }, card)
	-- A thin gold rule inside the edge, like a printed certificate's border.
	local inner = new("Frame", {
		Position = UDim2.fromOffset(9, 9),
		Size = UDim2.new(1, -18, 1, -18),
		BackgroundTransparency = 1,
		ZIndex = 30,
	}, card)
	new("UICorner", { CornerRadius = UDim.new(0, 9) }, inner)
	new("UIStroke", { Color = THEME.Gold, Thickness = 1, Transparency = 0.55 }, inner)

	local function line(name, y, height, size, color, font)
		return new("TextLabel", {
			Name = name,
			Position = UDim2.fromOffset(26, y),
			Size = UDim2.new(1, -52, 0, height),
			BackgroundTransparency = 1,
			Font = font or Enum.Font.GothamBold,
			TextSize = size,
			TextColor3 = color,
			TextWrapped = true,
			Text = "",
			ZIndex = 31,
		}, card)
	end
	local heading = line("Heading", 22, 16, 12, THEME.Gold)
	heading.Text = "P I L O T   C E R T I F I C A T E"
	local name = line("Rating", 44, 38, 30, Color3.new(1, 1, 1))
	local holder = line("Holder", 86, 20, 14, Color3.fromRGB(200, 208, 222), Enum.Font.GothamMedium)
	new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 114),
		Size = UDim2.fromOffset(150, 1),
		BackgroundColor3 = THEME.Gold,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		ZIndex = 31,
	}, card)
	local opens = line("Opens", 124, 44, 15, Color3.new(1, 1, 1), Enum.Font.GothamMedium)
	local totals = line("Totals", 172, 18, 12, Color3.fromRGB(170, 180, 198), Enum.Font.GothamMedium)
	local continue = new("TextButton", {
		Name = "Continue",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
		Size = UDim2.fromOffset(170, 40),
		BackgroundColor3 = Color3.fromRGB(50, 140, 80),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "Continue",
		ZIndex = 31,
	}, card)
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, continue)
	Ui.styleButton(continue)

	local function count(number, one, many)
		return string.format("%d %s", number, if number == 1 then one else many)
	end

	function certificate.shown()
		return showing
	end

	function certificate.hide()
		if not showing then
			return
		end
		showing = false
		card.Visible = false
		ctx.player:SetAttribute("Certificate", nil)
	end

	-- Shows the certificate for a rating (an entry of Config.Ratings) to the pilot
	-- whose logbook this is.
	function certificate.show(rating, book)
		name.Text = rating.Name
		holder.Text = "Awarded to " .. ctx.player.DisplayName
		opens.Text = "Now open: " .. rating.Opens .. "."
		totals.Text = string.format(
			"%s  ·  %s flown  ·  %s",
			count(book.Flights or 0, "flight", "flights"),
			count(book.Animals or 0, "animal", "animals"),
			count(book.Relaxed or 0, "relaxed arrival", "relaxed arrivals")
		)
		showing = true
		card.Visible = true
		card.GroupTransparency = 1
		scale.Scale = 0.8
		TweenService:Create(card, TweenInfo.new(0.25), { GroupTransparency = 0 }):Play()
		TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		ctx.player:SetAttribute("Certificate", rating.Key)
		-- Three notes, rising.
		task.spawn(function()
			for _, speed in { 0.8, 1, 1.25 } do
				if not showing then
					return
				end
				ctx.sounds.play("Chime", 0.45, speed)
				task.wait(0.16)
			end
		end)
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = continue
		end
	end

	continue.Activated:Connect(function()
		ctx.sounds.play("Click", 0.35)
		certificate.hide()
	end)

	return certificate
end

return Certificate
