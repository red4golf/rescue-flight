-- A test pilot: flies a whole request through the client's test hooks (the Debug
-- attributes on the player), so a playtest in Studio can be run from a script.
-- Not part of the game. To use it, put it in ReplicatedStorage as DevAutopilot for the
-- playtest and, from the client: require(game.ReplicatedStorage.DevAutopilot).run({ seed = 1, pick = 1 })
-- It reports through attributes on the player: AutoStage (where it has got to),
-- AutoErrorCount and AutoErrors (warnings and errors logged meanwhile).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.RescueFlight.Config)
local FlightModel = require(ReplicatedStorage.RescueFlight.FlightModel)

local Autopilot = {}

local player = Players.LocalPlayer
local strips = {}
for _, strip in Config.Strips do
	strips[strip.Name] = strip
end

local function get(name)
	return player:GetAttribute(name)
end

local function stage(text)
	player:SetAttribute("AutoStage", text)
end

local watching = false
local function watchLog()
	if watching then
		return
	end
	watching = true
	local seen = {}
	game:GetService("LogService").MessageOut:Connect(function(message, kind)
		if kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning then
			if #seen < 6 then
				table.insert(seen, message:sub(1, 160))
			end
			player:SetAttribute("AutoErrors", table.concat(seen, " || "))
			player:SetAttribute("AutoErrorCount", (get("AutoErrorCount") or 0) + 1)
		end
	end)
end

local function flat(v)
	return v * Vector3.new(1, 0, 1)
end

local function steerTo(point, climb)
	local forward = FlightModel.forward(get("Yaw"))
	local to = flat(point - get("Pos"))
	if to.Magnitude < 1 then
		return
	end
	to = to.Unit
	local turn = math.atan2(forward:Cross(to).Y, forward:Dot(to))
	player:SetAttribute("DebugSteer", Vector2.new(math.clamp(-turn * 2.5, -1, 1), climb or 0))
end

-- Flies to the strip and lands: out to a point a thousand studs off the nearer end of
-- the runway, then down the approach. Returns whether the plane ended up parked.
function Autopilot.flyTo(name)
	if get("Mode") == "parked" and get("Strip") == name then
		return true -- already there: a relay's animals can be waiting where the plane is
	end
	local strip = strips[name]
	local along = FlightModel.forward(strip.Yaw)
	local best, bestDistance
	for _, sign in { 1, -1 } do
		local heading = along * sign
		local threshold = strip.Center - heading * (strip.Length / 2)
		local out = threshold - heading * 1000
		local distance = flat(out - get("Pos")).Magnitude
		if not bestDistance or distance < bestDistance then
			best, bestDistance = { heading = heading, threshold = threshold, out = out }, distance
		end
	end
	local deadline = os.clock() + 240
	while os.clock() < deadline and flat(best.out - get("Pos")).Magnitude > 120 do
		steerTo(best.out, math.clamp((90 - get("Pos").Y) / 30, -1, 1))
		task.wait(0.05)
	end
	while os.clock() < deadline and get("Mode") ~= "parked" do
		local gone = (get("Pos") - best.threshold):Dot(best.heading)
		steerTo(best.threshold + best.heading * math.min(200, gone + 260), if get("Pos").Y > 60 then -1 else 0)
		task.wait(0.05)
	end
	player:SetAttribute("DebugSteer", Vector2.zero)
	return get("Mode") == "parked"
end

function Autopilot.act()
	player:SetAttribute("DebugAct", os.clock())
end

-- Flies the request in hand to the end, every trip of it. `options.pause` is how long
-- to stand at each stop before going on (default 9 seconds).
function Autopilot.fly(options)
	options = options or {}
	local pause = options.pause or 9
	local trip = 0
	while not get("Done") and trip < 4 do
		trip += 1
		if get("Phase") == "outbound" then
			Autopilot.act() -- take off
			task.wait(4)
			stage("trip " .. trip .. ": to pickup")
			if not Autopilot.flyTo(get("Pickup")) then
				stage("failed: never reached the pickup")
				return false
			end
			stage("trip " .. trip .. ": at pickup")
			task.wait(pause)
			Autopilot.act() -- load
			stage("trip " .. trip .. ": loading")
			task.wait(pause)
		end
		Autopilot.act() -- take off
		task.wait(4)
		stage("trip " .. trip .. ": to dropoff")
		if not Autopilot.flyTo(get("Dropoff")) then
			stage("failed: never reached the drop-off")
			return false
		end
		stage("trip " .. trip .. ": at dropoff")
		task.wait(pause)
	end
	stage("end: done=" .. tostring(get("Done")))
	return get("Done") == true
end

-- From the title screen: dismisses it, deals the board from `options.seed` (if given),
-- accepts card `options.pick` (default 1) and flies it. Runs in the background.
function Autopilot.run(options)
	options = options or {}
	watchLog()
	task.spawn(function()
		stage("start")
		player:SetAttribute("DebugSplash", os.clock())
		task.wait(2.5)
		if options.seed then
			player:SetAttribute("DebugSeed", options.seed)
			task.wait(1)
		end
		if options.plane then
			player:SetAttribute("DebugPlane", options.plane)
			task.wait(2)
		end
		stage("board")
		task.wait(options.boardPause or 2)
		-- Cleared first: setting an attribute to the value it already has changes nothing,
		-- so the same card twice running would not be picked.
		player:SetAttribute("DebugPick", nil)
		player:SetAttribute("DebugPick", options.pick or 1)
		task.wait(1)
		stage("accepted")
		task.wait(options.pause or 4)
		Autopilot.fly(options)
	end)
end

-- Waits until AutoStage contains `text` (a plain string), or `seconds` pass. Returns a
-- line of where things stand.
function Autopilot.waitFor(text, seconds)
	local deadline = os.clock() + (seconds or 120)
	while os.clock() < deadline do
		local at = tostring(get("AutoStage"))
		if at:find(text, 1, true) or at:find("failed", 1, true) or at:find("end:", 1, true) then
			break
		end
		task.wait(0.2)
	end
	return string.format(
		"stage '%s' mode %s strip %s phase %s done %s coins %s aboard %s waiting %s | errors %s %s",
		tostring(get("AutoStage")),
		tostring(get("Mode")),
		tostring(get("Strip")),
		tostring(get("Phase")),
		tostring(get("Done")),
		tostring(get("Coins")),
		tostring(get("Aboard")),
		tostring(get("Waiting")),
		tostring(get("AutoErrorCount") or 0),
		tostring(get("AutoErrors") or "")
	)
end

return Autopilot
