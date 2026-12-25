-- Fits the smooth plane meshes to the game and files them where PlaneModels looks.
-- Run in Studio's Edit mode after generating (or importing) a plane as a Model in
-- Workspace named as in SOURCES below. The source is then kept in
-- ServerStorage.PlaneMeshSources, so the script can be run again to change the fit. Each source is one or two MeshParts with the
-- nose along -Z: the airframe, and optionally a separate propeller (any MeshPart
-- with "propeller" in its name). The result is
-- ReplicatedStorage.RescueFlight.PlaneMeshes.<key>, holding Body and maybe Propeller.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local sources = ServerStorage:FindFirstChild("PlaneMeshSources")
if not sources then
	sources = Instance.new("Folder")
	sources.Name = "PlaneMeshSources"
	sources.Parent = ServerStorage
end

-- Scale: how much to grow the source. NoseZ: where its nose tip sits from the plane's
-- centre. WheelY: how far below the centre the wheels reach (2.9 for every plane, so
-- that it stands on the runway). Hub: where the part-built propeller goes, for a
-- source with no propeller of its own. DiscAt: where the part-built blur was drawn.
local SOURCES = {
	four = { Source = "MeshFour", Scale = 1.42, NoseZ = -13.9, WheelY = -2.9, DiscAt = Vector3.new(0, -0.3, -10.3) },
	six = { Source = "MeshSix", Scale = 1.81, NoseZ = -17.2, WheelY = -2.9, DiscAt = Vector3.new(0, -0.1, -12.7), Hub = Vector3.new(0, 5.15, -17.6) },
	-- The twin's blurs are a pair, drawn either side: Hub and DiscAt are the right-hand one.
	twin = { Source = "MeshTwin", Scale = 1.15, NoseZ = -17.8, WheelY = -2.9, DiscAt = Vector3.new(8.74, 0.1, -8.2), Hub = Vector3.new(8.74, 1.88, -12.5) },
}

local folder = ReplicatedStorage.RescueFlight:FindFirstChild("PlaneMeshes")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "PlaneMeshes"
	folder.Parent = ReplicatedStorage.RescueFlight
end

local report = {}
for key, spec in SOURCES do
	-- A fresh one in Workspace replaces the kept source.
	local fresh = workspace:FindFirstChild(spec.Source)
	if fresh then
		local kept = sources:FindFirstChild(spec.Source)
		if kept then
			kept:Destroy()
		end
		fresh.Parent = sources
	end
	local source = sources:FindFirstChild(spec.Source)
	if not source then
		table.insert(report, key .. ": no " .. spec.Source .. " in Workspace or kept, left as it was")
		continue
	end
	local work = source:Clone()
	work:ScaleTo(work:GetScale() * spec.Scale)
	local boxCFrame, boxSize = work:GetBoundingBox()
	local centre = Vector3.new(0, spec.WheelY + boxSize.Y / 2, spec.NoseZ + boxSize.Z / 2)
	local model = Instance.new("Model")
	model.Name = key
	local body, propeller
	for _, part in work:GetDescendants() do
		if part:IsA("MeshPart") then
			local isProp = part.Name:lower():find("propeller") ~= nil
			local fit = CFrame.new(centre) * boxCFrame:ToObjectSpace(part.CFrame)
			part.Name = if isProp then "Propeller" else "Body"
			part.Anchored = true
			part.CanCollide = false
			part:SetAttribute("Fit", fit)
			part.CFrame = fit
			part.Parent = model
			if isProp then
				propeller = part
			else
				body = part
			end
		end
	end
	work:Destroy()
	if not body then
		table.insert(report, key .. ": no airframe MeshPart found")
		continue
	end
	local hub = if propeller then propeller:GetAttribute("Fit").Position else spec.Hub
	body:SetAttribute("PropShift", hub - spec.DiscAt)
	model.PrimaryPart = body
	local old = folder:FindFirstChild(key)
	if old then
		old:Destroy()
	end
	model.Parent = folder
	table.insert(report, string.format("%s: %.1f wide, %.1f tall, %.1f long, propeller %s", key, boxSize.X, boxSize.Y, boxSize.Z, if propeller then "mesh" else "parts"))
end
return table.concat(report, "\n")
