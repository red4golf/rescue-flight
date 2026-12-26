-- Pushes the repo's scripts into the place open in Roblox Studio.
--
-- The repo is the source of truth; Studio holds a copy. Run this in Studio's Edit
-- datamodel (not during a play test) after changing files in the repo.
--
-- 1. Serve the repo on this computer (from the repo folder):
--        python -m http.server 8123 --bind 127.0.0.1
-- 2. Run in Studio (Edit):
--        local Http = game:GetService("HttpService")
--        return loadstring(Http:GetAsync("http://localhost:8123/tools/sync.luau?t=" .. os.clock(), true))()
--    With options:
--        ...)({ dry = true })          -- report what would change, write nothing
--        ...)({ autopilot = true })    -- also install tests/Autopilot.luau as ReplicatedStorage.DevAutopilot
--        ...)({ autopilot = false })   -- remove DevAutopilot (do this before saving the place)
-- 3. Stop the web server.
--
-- It returns a report: which scripts were updated or created, which were already the
-- same, and any file that failed to compile (those are left alone in Studio).
--
-- Where files go:
--   src/<Service>/a/b/Name.luau          -> game.<Service>.a.b.Name            (ModuleScript)
--   src/.../Name.server.luau             -> ... Name                           (Script)
--   src/.../Name.client.luau             -> ... Name                           (LocalScript)
--   src/StarterPlayerScripts/...         -> game.StarterPlayer.StarterPlayerScripts...
--   tests/Name_Test.luau                 -> game.ServerStorage.UnitTest.Cases.Name_Test
--   tests/RunUnitTest.luau               -> game.ServerStorage.UnitTest.RunUnitTest
--   tests/Autopilot.luau                 -> only with the autopilot option (test-only)
-- Missing scripts and folders are created.

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ScriptEditorService = game:GetService("ScriptEditorService")

local options = ... or {}
local BASE = options.base or "http://localhost:8123/"

if RunService:IsRunning() then
	error("sync: run this in Edit, with the play test stopped")
end

local function fetch(path)
	local text = HttpService:GetAsync(BASE .. path .. "?t=" .. os.clock(), true)
	return (text:gsub("\r\n", "\n"))
end

-- The names in a folder, from the web server's directory listing. Folders end in "/".
local function list(folder)
	local names = {}
	for name in fetch(folder):gmatch('href="([^"?]+)"') do
		if not name:find("^%.") and not name:find("^/") then
			table.insert(names, name)
		end
	end
	return names
end

local function walk(folder, found)
	for _, name in list(folder) do
		if name:sub(-1) == "/" then
			walk(folder .. name, found)
		elseif name:sub(-5) == ".luau" then
			table.insert(found, folder .. name)
		end
	end
	return found
end

-- Where a repo file lives in the place: the names from the service down, and its class.
local function target(path)
	local parts = path:split("/")
	local file = table.remove(parts)
	local class = "ModuleScript"
	local name = file:gsub("%.luau$", "")
	if name:find("%.server$") then
		class, name = "Script", name:gsub("%.server$", "")
	elseif name:find("%.client$") then
		class, name = "LocalScript", name:gsub("%.client$", "")
	end
	if parts[1] == "src" then
		table.remove(parts, 1)
		if parts[1] == "StarterPlayerScripts" then
			table.insert(parts, 1, "StarterPlayer")
		end
	elseif parts[1] == "tests" then
		if name:find("_Test$") then
			parts = { "ServerStorage", "UnitTest", "Cases" }
		elseif name == "RunUnitTest" then
			parts = { "ServerStorage", "UnitTest" }
		else
			return nil
		end
	else
		return nil
	end
	table.insert(parts, name)
	return parts, class
end

local report = { updated = {}, created = {}, same = 0, failed = {} }

local function push(path, parts, class)
	local source = fetch(path)
	local compiled, problem = loadstring(source, path)
	if not compiled then
		table.insert(report.failed, path .. ": " .. tostring(problem))
		return
	end
	local parent = game:GetService(parts[1])
	for i = 2, #parts - 1 do
		local child = parent:FindFirstChild(parts[i])
		if not child then
			if options.dry then
				table.insert(report.created, table.concat(parts, "."))
				return
			end
			child = Instance.new("Folder")
			child.Name = parts[i]
			child.Parent = parent
		end
		parent = child
	end
	local name = parts[#parts]
	local script = parent:FindFirstChild(name)
	if script and not script:IsA("LuaSourceContainer") then
		table.insert(report.failed, path .. ": " .. script:GetFullName() .. " is a " .. script.ClassName)
		return
	end
	if script and script.Source == source then
		report.same += 1
		return
	end
	table.insert(if script then report.updated else report.created, table.concat(parts, "."))
	if options.dry then
		return
	end
	if not script then
		script = Instance.new(class)
		script.Name = name
		script.Parent = parent
	end
	ScriptEditorService:UpdateSourceAsync(script, function()
		return source
	end)
end

local files = walk("src/", {})
for _, name in list("tests/") do
	if name:sub(-5) == ".luau" then
		table.insert(files, "tests/" .. name)
	end
end
for _, path in files do
	local parts, class = target(path)
	if parts then
		push(path, parts, class)
	end
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
if options.autopilot == true then
	push("tests/Autopilot.luau", { "ReplicatedStorage", "DevAutopilot" }, "ModuleScript")
elseif options.autopilot == false and not options.dry then
	local pilot = ReplicatedStorage:FindFirstChild("DevAutopilot")
	if pilot then
		pilot:Destroy()
	end
end

local lines = {
	string.format(
		"%s%d updated, %d created, %d already the same, %d failed",
		if options.dry then "DRY RUN: " else "",
		#report.updated,
		#report.created,
		report.same,
		#report.failed
	),
}
for _, key in { "updated", "created", "failed" } do
	for _, item in report[key] do
		table.insert(lines, key .. ": " .. item)
	end
end
table.insert(
	lines,
	if ReplicatedStorage:FindFirstChild("DevAutopilot")
		then "DevAutopilot is in the place: remove it before saving"
		else "DevAutopilot is not in the place"
)
return table.concat(lines, "\n")
