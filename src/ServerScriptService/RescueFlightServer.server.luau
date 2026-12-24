-- Rescue Flight server: keeps each pilot's logbook and coins, and saves them.
-- In Studio this lives at ServerScriptService.RescueFlightServer.
-- Flying happens on each player's own client; the server only keeps the record. It
-- checks every flight a client reports against what the game could really produce
-- (see Logbook.cleanEntry) and refuses reports that come too close together.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local shared = ReplicatedStorage:WaitForChild("RescueFlight")
local Config = require(shared:WaitForChild("Config"))
local Logbook = require(shared:WaitForChild("Logbook"))
local Profiles = require(ServerStorage:WaitForChild("RescueFlight"):WaitForChild("Profiles"))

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

-- Test hook, in Studio only: setting a player's DebugGrant attribute on the server
-- gives that pilot the coins.
if RunService:IsStudio() then
	local function watch(player)
		player:GetAttributeChangedSignal("DebugGrant"):Connect(function()
			profiles:load(player.UserId)
			profiles:grant(player.UserId, player:GetAttribute("DebugGrant"))
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

Players.PlayerRemoving:Connect(function(player)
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
