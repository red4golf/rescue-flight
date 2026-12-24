-- Builds the sea, the islands and the sky in the open place, in place of the grey-box
-- sea slabs, island discs, whitecaps, rocks and slab clouds.
-- Run it in Studio's command bar (or through the Studio connection) in Edit mode, after
-- build_greybox.luau. Safe to run again: it clears the terrain and rebuilds it.
--
-- The plane has no collisions and never flies below Config.MinAlt, so everything inside
-- the flying area is kept lower than that: an island under each strip, flat along the
-- runway and both approaches, and low islets between them. Taller hills stand only well
-- outside the map, as a horizon.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- A clone avoids a stale cached copy of the module.
local Config = require(ReplicatedStorage.RescueFlight.Config:Clone())
local terrain = workspace.Terrain
local greyBox = workspace:FindFirstChild("GreyBox")
assert(greyBox, "Run build_greybox.luau first")

local SEED = 11
local VOXEL = 4
local TILE = 128 -- studs; terrain is written a tile at a time
local SEA_FLOOR = -20 -- top of the sand under the sea
local BOTTOM = -28
local PAD = 1.2 -- height of the flat ground around a runway
local LOW_MAX = 17 -- tallest ground inside the flying area; Config.MinAlt is 25
local bounds = Config.MapBounds
local SEA = { MinX = -3600, MaxX = 3600, MinZ = -6100, MaxZ = 2400 }

local function forward(yaw)
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end
local function right(yaw)
	return Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
end
local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
-- Noise in 0..1, in a few layers.
local function fbm(x, z, scale, seed)
	local total = math.noise(x / scale, z / scale, seed) + 0.5 * math.noise(x / scale * 2.1, z / scale * 2.1, seed + 9) + 0.25 * math.noise(x / scale * 4.3, z / scale * 4.3, seed + 17)
	return math.clamp(0.5 + total / 1.75, 0, 1)
end

---------------------------------------------------------------------------
-- Islands
---------------------------------------------------------------------------

-- Each island: Center, Radius, Height (of its hills above the shore), and for a strip
-- island the runway it must stay flat for.
local islands = {}
for index, strip in Config.Strips do
	table.insert(islands, { Center = strip.Center, Radius = 430, Height = LOW_MAX - PAD, Base = PAD, Strip = strip, Seed = SEED + index * 31 })
end
local rng = Random.new(SEED)
local function clearOf(pos, radius, margin)
	for _, island in islands do
		if (pos - island.Center).Magnitude < island.Radius + radius + margin then
			return false
		end
	end
	return true
end
-- Low islets between the strips.
local tries = 0
local islets = 0
while islets < 14 and tries < 400 do
	tries += 1
	local radius = rng:NextNumber(70, 170)
	local pos = Vector3.new(rng:NextNumber(bounds.MinX - 300, bounds.MaxX + 300), 0, rng:NextNumber(bounds.MinZ - 200, bounds.MaxZ + 200))
	if clearOf(pos, radius, 260) then
		islets += 1
		table.insert(islands, { Center = pos, Radius = radius, Height = rng:NextNumber(6, LOW_MAX - 2), Base = 1, Seed = SEED + 200 + islets * 13 })
	end
end
-- Tall islands on the horizon, well outside the map.
local far = {
	{ -3050, -700 }, { -3000, -2700 }, { -2700, -4900 }, { 300, -5600 }, { 2900, -4700 }, { 3050, -2300 }, { 2950, -200 }, { 1500, 1800 }, { -1700, 1850 },
}
for index, at in far do
	table.insert(islands, { Center = Vector3.new(at[1], 0, at[2]), Radius = rng:NextNumber(330, 480), Height = rng:NextNumber(90, 170), Base = 1, Tall = true, Seed = SEED + 500 + index * 7 })
end

-- The height of one island's ground at a point and how far inland the point is (0 at
-- the waterline, 1 well inland), or nil outside the island. Third, whether the point
-- is on the mown ground around a runway.
local function islandHeight(island, x, z)
	local dx, dz = x - island.Center.X, z - island.Center.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	local reach = island.Radius * 1.45
	if distance > reach then
		return nil
	end
	-- A wobbly coastline.
	local coast = island.Radius * (0.85 + 0.5 * fbm(x, z, island.Radius * 0.9, island.Seed))
	local inland = smooth((coast - distance) / (island.Radius * 0.32)) -- 0 at the waterline, 1 well inland
	local shore = smooth((coast * 1.18 - distance) / (coast * 0.18)) -- the seabed rising to the beach
	local height = SEA_FLOOR + (island.Base - SEA_FLOOR) * shore
	local hills = island.Height * inland * fbm(x, z, if island.Tall then 260 else 110, island.Seed + 3)
	if island.Tall then
		hills *= 0.35 + 0.65 * smooth((coast * 0.75 - distance) / (coast * 0.6)) -- highest in the middle
	end
	local strip = island.Strip
	local mown = false
	if strip then
		-- Flat beside the runway and under both approaches.
		local side = dx * right(strip.Yaw).X + dz * right(strip.Yaw).Z
		local lateral = math.abs(side)
		local along = math.abs(dx * forward(strip.Yaw).X + dz * forward(strip.Yaw).Z)
		-- The airfield's apron and buildings (studio/build_airports.luau) stand on the
		-- right of the strip, beside its middle: the level ground reaches further there.
		local airfield = if side > 0 then 70 * smooth((150 - along) / 50) else 0
		hills *= smooth((lateral - 95 - airfield) / 130)
		-- Dry land right out to both ends of the runway, whatever the coastline does.
		local apron = smooth((strip.Length / 2 + 70 - along) / 50) * smooth((85 + airfield - lateral) / 40)
		height = math.max(height, SEA_FLOOR + (PAD - SEA_FLOOR) * apron)
		inland = math.max(inland, apron)
		mown = (lateral < 90 and along < strip.Length / 2 + 60) or (side > 0 and side < 140 and along < 100)
	end
	return height + hills, inland, mown
end

local function groundHeight(x, z)
	local best, bestInland, bestMown = SEA_FLOOR, 0, false
	for _, island in islands do
		local dx, dz = x - island.Center.X, z - island.Center.Z
		if math.abs(dx) < island.Radius * 1.45 and math.abs(dz) < island.Radius * 1.45 then
			local height, inland, mown = islandHeight(island, x, z)
			if height and height > best then
				best, bestInland, bestMown = height, inland, mown
			end
		end
	end
	return best, bestInland, bestMown
end

local Material = Enum.Material
local function groundMaterial(x, z, height, slope, inland, mown)
	-- Long grass grows only on the Grass material. Around a runway the ground is
	-- mown, so that nothing grows through the runway or hides the animals beside it.
	if mown then
		return Material.LeafyGrass
	elseif height < 2.6 and inland < 0.55 then
		return Material.Sand
	elseif slope > 1.1 or height > 120 then
		return Material.Rock
	elseif height > 70 then
		return if fbm(x, z, 60, SEED + 40) > 0.5 then Material.Rock else Material.Ground
	elseif fbm(x, z, 90, SEED + 50) > 0.62 then
		return Material.LeafyGrass
	end
	return Material.Grass
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

terrain:Clear()

-- Sea and seabed, in tiles so Studio never stalls on one huge fill.
local SEA_TILE = 1024
local fills = 0
for x = SEA.MinX, SEA.MaxX - 1, SEA_TILE do
	for z = SEA.MinZ, SEA.MaxZ - 1, SEA_TILE do
		local sizeX = math.min(SEA_TILE, SEA.MaxX - x)
		local sizeZ = math.min(SEA_TILE, SEA.MaxZ - z)
		local centre = Vector3.new(x + sizeX / 2, 0, z + sizeZ / 2)
		terrain:FillBlock(CFrame.new(centre + Vector3.new(0, SEA_FLOOR / 2, 0)), Vector3.new(sizeX, -SEA_FLOOR, sizeZ), Material.Water)
		terrain:FillBlock(CFrame.new(centre + Vector3.new(0, (SEA_FLOOR + BOTTOM) / 2, 0)), Vector3.new(sizeX, SEA_FLOOR - BOTTOM, sizeZ), Material.Sand)
		fills += 1
		if fills % 6 == 0 then
			task.wait()
		end
	end
end

-- Land: every tile that an island touches is written whole, sea included.
local tiles = {}
for _, island in islands do
	local reach = island.Radius * 1.45
	for tx = math.floor((island.Center.X - reach) / TILE), math.floor((island.Center.X + reach) / TILE) do
		for tz = math.floor((island.Center.Z - reach) / TILE), math.floor((island.Center.Z + reach) / TILE) do
			tiles[tx .. "," .. tz] = { tx, tz }
		end
	end
end
local columns = TILE / VOXEL
local written = 0
local highestInside = 0
for _, tile in tiles do
	local x0, z0 = tile[1] * TILE, tile[2] * TILE
	local heights, inlands, mowns, top = {}, {}, {}, SEA_FLOOR
	for ix = 0, columns + 1 do
		heights[ix], inlands[ix], mowns[ix] = {}, {}, {}
		for iz = 0, columns + 1 do
			local height, inland, mown = groundHeight(x0 + (ix - 0.5) * VOXEL, z0 + (iz - 0.5) * VOXEL)
			heights[ix][iz], inlands[ix][iz], mowns[ix][iz] = height, inland, mown
			top = math.max(top, height)
		end
	end
	if top > SEA_FLOOR + 0.01 then
		local layers = math.ceil((top - BOTTOM) / VOXEL) + 1
		layers = math.max(layers, (0 - BOTTOM) / VOXEL)
		local materials, occupancy = table.create(columns), table.create(columns)
		for ix = 1, columns do
			materials[ix], occupancy[ix] = table.create(layers), table.create(layers)
			for iy = 1, layers do
				materials[ix][iy], occupancy[ix][iy] = table.create(columns), table.create(columns)
			end
			for iz = 1, columns do
				local height = heights[ix][iz]
				local x, z = x0 + (ix - 0.5) * VOXEL, z0 + (iz - 0.5) * VOXEL
				local slope = math.max(math.abs(heights[ix + 1][iz] - heights[ix - 1][iz]), math.abs(heights[ix][iz + 1] - heights[ix][iz - 1])) / (2 * VOXEL)
				local ground = groundMaterial(x, z, height, slope, inlands[ix][iz], mowns[ix][iz])
				if x > bounds.MinX - 400 and x < bounds.MaxX + 400 and z > bounds.MinZ - 300 and z < bounds.MaxZ + 300 then
					highestInside = math.max(highestInside, height)
				end
				for iy = 1, layers do
					local bottom = BOTTOM + (iy - 1) * VOXEL
					local filled = math.clamp((height - bottom) / VOXEL, 0, 1)
					if bottom < 0 then
						-- Below sea level a voxel is land or water, never part of each.
						if filled >= 0.5 then
							materials[ix][iy][iz], occupancy[ix][iy][iz] = (if bottom < height - 8 then Material.Rock else ground), 1
						else
							materials[ix][iy][iz], occupancy[ix][iy][iz] = Material.Water, 1
						end
					elseif filled > 0 then
						materials[ix][iy][iz], occupancy[ix][iy][iz] = ground, filled
					else
						materials[ix][iy][iz], occupancy[ix][iy][iz] = Material.Air, 0
					end
				end
			end
		end
		local region = Region3.new(Vector3.new(x0, BOTTOM, z0), Vector3.new(x0 + TILE, BOTTOM + layers * VOXEL, z0 + TILE))
		terrain:WriteVoxels(region, VOXEL, materials, occupancy)
		written += 1
		if written % 4 == 0 then
			task.wait()
		end
	end
end

terrain.WaterColor = Color3.fromRGB(28, 96, 128)
terrain.WaterTransparency = 0.45
terrain.WaterReflectance = 0.25
terrain.WaterWaveSize = 0.22
terrain.WaterWaveSpeed = 12
terrain:SetMaterialColor(Material.Grass, Color3.fromRGB(104, 142, 76))
terrain:SetMaterialColor(Material.LeafyGrass, Color3.fromRGB(96, 134, 72))
terrain:SetMaterialColor(Material.Sand, Color3.fromRGB(214, 196, 150))

---------------------------------------------------------------------------
-- Grey-box pieces the terrain replaces, and the runways sitting on it
---------------------------------------------------------------------------

for _, name in { "Sea", "Scenery" } do
	local folder = greyBox:FindFirstChild(name)
	if folder then
		folder:Destroy()
	end
end
for _, strip in Config.Strips do
	local folder = greyBox:FindFirstChild(strip.Name)
	local island = folder and folder:FindFirstChild("Island")
	if island then
		island:Destroy()
	end
	-- A thicker slab, top where it was, bedded in a shallow cutting: terrain is too
	-- coarse to lie flat under a slab without showing through it.
	local runway = folder and folder:FindFirstChild("Runway")
	if runway then
		local frame = CFrame.new(strip.Center) * CFrame.Angles(0, strip.Yaw, 0)
		terrain:FillBlock(frame * CFrame.new(0, 3, 0), Vector3.new(strip.Width + 4, 14, strip.Length + 4), Material.Air)
		runway.Size = Vector3.new(strip.Width + 12, 10, strip.Length + 12)
		runway.CFrame = frame * CFrame.new(0, -2.4, 0)
	end
end

-- Open sea beyond the terrain, out to the horizon: flat parts the colour of the water.
local skirt = Instance.new("Folder")
skirt.Name = "FarSea"
local FAR = 26000
local function seaPart(minX, maxX, minZ, maxZ)
	local part = Instance.new("Part")
	part.Name = "FarSea"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(40, 104, 134)
	part.Size = Vector3.new(maxX - minX, 2, maxZ - minZ)
	part.Position = Vector3.new((minX + maxX) / 2, -1.6, (minZ + maxZ) / 2)
	part.Parent = skirt
end
seaPart(-FAR, SEA.MinX, -FAR, FAR)
seaPart(SEA.MaxX, FAR, -FAR, FAR)
seaPart(SEA.MinX, SEA.MaxX, -FAR, SEA.MinZ)
seaPart(SEA.MinX, SEA.MaxX, SEA.MaxZ, FAR)
skirt.Parent = greyBox

---------------------------------------------------------------------------
-- Sky
---------------------------------------------------------------------------

local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
clouds.Cover = 0.58
clouds.Density = 0.75
clouds.Color = Color3.fromRGB(255, 255, 255)
clouds.Parent = terrain

local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
if atmosphere then
	atmosphere.Density = 0.22
	atmosphere.Offset = 0.2
	atmosphere.Haze = 1
	atmosphere.Glare = 0.2
	atmosphere.Color = Color3.fromRGB(205, 220, 235)
	atmosphere.Decay = Color3.fromRGB(120, 140, 165)
end

return string.format("%d islands, %d land tiles, highest ground inside the flying area %.1f (MinAlt %d)", #islands, written, highestInside, Config.MinAlt)
