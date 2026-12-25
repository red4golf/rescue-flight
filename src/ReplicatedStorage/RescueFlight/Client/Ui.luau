-- What every menu and panel shares: the instance builder, the colours, and the look
-- of panels, cards and buttons. In Studio this lives at
-- ReplicatedStorage.RescueFlight.Client.Ui.

local Ui = {}

-- Makes an instance, sets its properties, then parents it.
function Ui.new(class, props, parent)
	local inst = Instance.new(class)
	for key, value in props do
		inst[key] = value
	end
	inst.Parent = parent
	return inst
end

-- One look for every menu: deep navy panels with a soft-lit header and a thin edge,
-- cards outlined in the colour of what they are about, and buttons with a little depth.
local THEME = {
	Panel = Color3.fromRGB(16, 24, 38),
	Header = Color3.fromRGB(44, 66, 104),
	Edge = Color3.fromRGB(120, 160, 210),
	CardEdge = Color3.fromRGB(78, 92, 120),
	Gold = Color3.fromRGB(255, 205, 90),
}
function Ui.stylePanel(panel)
	panel.BackgroundColor3 = THEME.Panel
	Ui.new("UIStroke", { Color = THEME.Edge, Thickness = 1.5, Transparency = 0.45 }, panel)
	local header = Ui.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 64),
		BackgroundColor3 = THEME.Header,
		BorderSizePixel = 0,
		ZIndex = panel.ZIndex,
	}, panel)
	Ui.new("UICorner", { CornerRadius = UDim.new(0, 14) }, header)
	Ui.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
	}, header)
end
function Ui.styleCard(card, accent)
	Ui.new("UIStroke", {
		Color = if accent then accent:Lerp(Color3.new(1, 1, 1), 0.25) else THEME.CardEdge,
		Thickness = 1.5,
		Transparency = 0.25,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, card)
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 204, 226)),
	}, card)
end
function Ui.styleButton(b)
	Ui.new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1, Transparency = 0.7, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 210, 220)),
	}, b)
end
-- A small picture for each kind of animal, for the request cards.
function Ui.kindIcon(kind)
	if kind:find("cat") or kind:find("kitten") then
		return "\u{1F408}"
	elseif kind:find("rabbit") then
		return "\u{1F407}"
	end
	return "\u{1F415}"
end

function Ui.withCommas(number)
	local text = tostring(math.round(number))
	local count
	repeat
		text, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
	until count == 0
	return text
end

function Ui.countEase(t)
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end
Ui.THEME = THEME

return Ui
