-- Rescue Flight server: keeps each pilot's logbook and coins, and saves them.
-- In Studio this lives at ServerScriptService.RescueFlightServer.
-- Flying happens on each player's own client; the server keeps the record. It checks
-- every flight a client reports against what the game could really produce (see
-- Logbook.cleanEntry) and refuses reports that come too close together. It also holds
-- the requests that pilots share (TeamJobs), and passes each pilot's plane on to the
-- others so they can see one another.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local shared = ReplicatedStorage:WaitForChild("RescueFlight")
local Config = require(shared:WaitForChild("Config"))
local Logbook = require(shared:WaitForChild("Logbook"))
local Requests = require(shared:WaitForChild("Requests"))
local Profiles = require(ServerStorage:WaitForChild("RescueFlight"):WaitForChild("Profiles"))
local TeamJobs = require(ServerStorage:WaitForChild("RescueFlight"):WaitForChild("TeamJobs"))

-- An unpublished place has no data stores: then nothing is saved, and the game says so.
local store = nil
pcall(function()
	store = DataStoreService:GetDataStore(Config.Logbook.StoreName)
end)
local profiles = Profiles.new(Config, Logbook, store)

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local getLogbook = Instance.new("RemoteFunction")
getLogbook.Name = "GetLogbook"
getLogbook.Parent = remotes
local recordFlight = Instance.new("RemoteFunction")
recordFlight.Name = "RecordFlight"
recordFlight.Parent = remotes
local buyPlane = Instance.new("RemoteFunction")
buyPlane.Name = "BuyPlane"
buyPlane.Parent = remotes
local choosePlane = Instance.new("RemoteFunction")
choosePlane.Name = "ChoosePlane"
choosePlane.Parent = remotes
local function remote(class, name)
	local made = Instance.new(class)
	made.Name = name
	made.Parent = remotes
	return made
end
local getTeamJobs = remote("RemoteFunction", "GetTeamJobs")
local claimTeamJob = remote("RemoteFunction", "ClaimTeamJob")
local finishTeamJob = remote("RemoteEvent", "FinishTeamJob")
local teamNews = remote("RemoteEvent", "TeamNews")
local pose = remote("UnreliableRemoteEvent", "Pose")
local callout = remote("RemoteEvent", "Callout")
remotes.Parent = shared

-- Returns the pilot's logbook, whether it is being saved, and the flights that news
-- has just arrived for.
getLogbook.OnServerInvoke = function(player)
	return profiles:load(player.UserId)
end

-- Records a finished flight. Returns the logbook, whether it was saved, and the
-- earlier flights that news has just arrived for, or nil if the report was refused.
recordFlight.OnServerInvoke = function(player, rawEntry)
	profiles:load(player.UserId)
	local book, fresh = profiles:record(player.UserId, rawEntry, os.time())
	if not book then
		return nil
	end
	return book, profiles:save(player.UserId), fresh
end

-- Buys a plane with the pilot's coins, or switches to one they own. Each returns the
-- logbook and whether it was saved, or nil if it was refused.
local function planeRequest(owned)
	return function(player, key)
		profiles:load(player.UserId)
		local book = profiles:plane(player.UserId, key, owned)
		if not book then
			return nil
		end
		return book, profiles:save(player.UserId)
	end
end
buyPlane.OnServerInvoke = planeRequest(false)
choosePlane.OnServerInvoke = planeRequest(true)

-- Team requests: the jobs every pilot shares.
local teamJobs = TeamJobs.new(Config, Requests, Random.new())
teamJobs:refill(os.time())

-- The open jobs, with the name of each pilot who has animals in the air.
getTeamJobs.OnServerInvoke = function()
	teamJobs:refill(os.time())
	local list = teamJobs:view()
	for _, job in list do
		for _, load in job.Loads do
			local pilot = Players:GetPlayerByUserId(load.Pilot)
			load.Name = if pilot then pilot.DisplayName elseif load.Pilot < 0 then "Test pilot" else "Another pilot"
		end
	end
	return list
end

-- Gives the pilot a load from a job, to fly in the plane their logbook says they fly.
claimTeamJob.OnServerInvoke = function(player, jobId, leg)
	local book = profiles:load(player.UserId)
	teamJobs:refill(os.time())
	return teamJobs:claim(player.UserId, jobId, leg, book and book.Plane, os.time())
end

-- Pays everyone who helped with a job that has just been finished, and tells them.
local function payTeam(result)
	if not result or not result.Done then
		return
	end
	local job = result.Job
	local town = Requests.stripNamed(Config, job.Stops[#job.Stops]).Town
	local animals = {}
	for _, name in job.Delivered do
		table.insert(animals, { Name = name })
	end
	local text
	if job.Kind == "relay" then
		text = string.format("The relay is complete: %s made it to %s. +%d coins for every pilot who flew a leg.", Requests.names(animals), town, result.Bonus)
	else
		text = string.format("All %d animals are safe in %s. +%d coins for every pilot who helped.", job.Total, town, result.Bonus)
	end
	for _, userId in result.Helpers do
		local helper = Players:GetPlayerByUserId(userId)
		if helper then
			profiles:grant(userId, result.Bonus)
			teamNews:FireClient(helper, text, result.Bonus)
		elseif userId > 0 then
			-- Gone home before the job was done: the bonus goes into their saved logbook.
			task.spawn(function()
				profiles:grant(userId, result.Bonus)
			end)
		end
	end
	teamJobs:refill(os.time())
end

finishTeamJob.OnServerEvent:Connect(function(player, delivered, calm)
	payTeam(teamJobs:finish(player.UserId, delivered, calm, os.time()))
end)

-- Other pilots' planes. Each client sends where its plane is; the server checks it is
-- a place a plane could be and passes it on, no more often than the game sends them.
local lastPose, lastWhere, lastCall = {}, {}, {}
local bounds = Config.MapBounds
pose.OnServerEvent:Connect(function(player, where, key)
	local now = os.clock()
	if typeof(where) ~= "CFrame" or type(key) ~= "string" or now - (lastPose[player] or 0) < 0.5 / Config.Team.PoseRate then
		return
	end
	local p = where.Position
	if p ~= p or not Requests.planeNamed(Config, key) then
		return
	end
	if p.X < bounds.MinX - 2000 or p.X > bounds.MaxX + 2000 or p.Z < bounds.MinZ - 2000 or p.Z > bounds.MaxZ + 2000 or p.Y < -50 or p.Y > 3000 then
		return
	end
	lastPose[player] = now
	lastWhere[player] = p
	for _, other in Players:GetPlayers() do
		if other ~= player then
			pose:FireClient(other, player.UserId, player.DisplayName, where, key)
		end
	end
end)

-- Callouts: a pilot picks one of a few set things to say (Config.Team.Callouts), and
-- the others are told, with where that pilot's plane was last seen. No words are sent,
-- only which one, so there is nothing to filter.
callout.OnServerEvent:Connect(function(player, index)
	local now = os.clock()
	if type(index) ~= "number" or not Config.Team.Callouts[index] or now - (lastCall[player] or -math.huge) < Config.Team.CalloutEvery then
		return
	end
	lastCall[player] = now
	local where = lastWhere[player] or Config.Strips[1].Center
	for _, other in Players:GetPlayers() do
		if other ~= player then
			callout:FireClient(other, player.UserId, player.DisplayName, index, where)
		end
	end
end)

-- Test hooks, in Studio only, set as attributes of a player on the server:
--   DebugGrant: gives that pilot the coins.
--   DebugFlights: gives that pilot the logbook totals of someone with that many
--     flights, to test pilot ratings, with every checkride passed, or as many as
--     DebugCheckrides says (set that first).
--   DebugTeamHelp: a made-up pilot flies that leg of the open relay (or, with 0, a
--     load of the big job), so that one tester can see a job shared.
--   DebugTeamHold: the made-up pilot takes that leg's load (0: one of the big job's)
--     and keeps it in the air.
--   DebugGhost: while true, a made-up pilot's plane circles the first airfield.
--   DebugGhostCall: the made-up pilot makes that callout, from beside the first airfield.
if RunService:IsStudio() then
	local function watch(player)
		player:GetAttributeChangedSignal("DebugTeamHelp"):Connect(function()
			local leg = player:GetAttribute("DebugTeamHelp")
			if type(leg) ~= "number" then
				return
			end
			teamJobs:refill(os.time())
			for _, job in teamJobs:view() do
				if (job.Kind == "relay") == (leg > 0) then
					local load = teamJobs:claim(-1, job.Id, math.max(leg, 1), "four", os.time() - 120)
					player:SetAttribute("DebugTeamHelped", if load then table.concat(load.Animals, ",") .. ">" .. load.To else "nothing")
					local result = teamJobs:finish(-1, true, {}, os.time())
					if result and result.Done then
						-- The made-up pilot is nobody to pay: tell the real ones.
						payTeam(result)
					end
				end
			end
		end)
		player:GetAttributeChangedSignal("DebugTeamHold"):Connect(function()
			local leg = player:GetAttribute("DebugTeamHold")
			if type(leg) ~= "number" then
				return
			end
			teamJobs:refill(os.time())
			for _, job in teamJobs:view() do
				if (job.Kind == "relay") == (leg > 0) then
					teamJobs:claim(-1, job.Id, math.max(leg, 1), "four", os.time())
				end
			end
		end)
		player:GetAttributeChangedSignal("DebugGhostCall"):Connect(function()
			local index = player:GetAttribute("DebugGhostCall")
			if type(index) == "number" and Config.Team.Callouts[index] then
				callout:FireClient(player, -1, "Test pilot", index, Config.Strips[1].Center + Vector3.new(260, 70, 0))
			end
		end)
		player:GetAttributeChangedSignal("DebugGhost"):Connect(function()
			if player:GetAttribute("DebugGhost") ~= true then
				return
			end
			task.spawn(function()
				local centre = Config.Strips[1].Center + Vector3.new(0, 70, 0)
				while player.Parent and player:GetAttribute("DebugGhost") == true do
					local angle = os.clock() * 0.25
					local at = centre + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 260
					local heading = Vector3.new(-math.sin(angle), 0, math.cos(angle))
					pose:FireClient(player, -1, "Test pilot", CFrame.lookAt(at, at + heading) * CFrame.Angles(0, 0, math.rad(-18)), "six")
					task.wait(1 / Config.Team.PoseRate)
				end
			end)
		end)
		player:GetAttributeChangedSignal("DebugGrant"):Connect(function()
			profiles:load(player.UserId)
			profiles:grant(player.UserId, player:GetAttribute("DebugGrant"))
		end)
		player:GetAttributeChangedSignal("DebugFlights"):Connect(function()
			profiles:load(player.UserId)
			profiles:logged(player.UserId, player:GetAttribute("DebugFlights"), player:GetAttribute("DebugCheckrides"))
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

Players.PlayerRemoving:Connect(function(player)
	-- Animals the pilot was carrying for a team request go back to wait.
	teamJobs:release(player.UserId)
	lastPose[player], lastWhere[player], lastCall[player] = nil, nil, nil
	profiles:release(player.UserId)
end)

game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			profiles:release(player.UserId)
		end)
	end
	task.wait(2)
end)
