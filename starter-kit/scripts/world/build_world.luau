--!strict
-- Compiles src/shared/World/LayoutSpec.luau into build/World.rbxm for Studio-free Rojo builds.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local LayoutSpec = require("../../src/shared/World/LayoutSpec")

local function toColor3(rgb: { number }): any
	return roblox.Color3.fromRGB(rgb[1] or 128, rgb[2] or 128, rgb[3] or 128)
end

local function toVec3(v: LayoutSpec.Vec3Spec): any
	return roblox.Vector3.new(v.x, v.y, v.z)
end

local function resolveMaterial(name: string): any
	local ok, mat = pcall(function()
		return (roblox.Enum.Material :: any)[name]
	end)
	if ok and mat ~= nil then
		return mat
	end
	return roblox.Enum.Material.SmoothPlastic
end

local worldFolder = roblox.Instance.new("Folder")
worldFolder.Name = "World"

local geometryFolder = roblox.Instance.new("Folder")
geometryFolder.Name = "Geometry"
geometryFolder.Parent = worldFolder

for _, block in ipairs(LayoutSpec.Blocks) do
	local part = roblox.Instance.new("Part")
	part.Name = block.name
	part.Anchored = true
	part.Size = toVec3(block.size)
	part.CFrame = roblox.CFrame.new(toVec3(block.position))
	part.Color = toColor3(block.colorRgb)
	part.Material = resolveMaterial(block.material)
	local canCollide = if block.canCollide == nil then true else block.canCollide
	part.CanCollide = canCollide
	part.CastShadow = if block.castShadow == nil then canCollide else block.castShadow
	if not canCollide then
		part.CanQuery = false
		part.CanTouch = false
	end
	part.Parent = geometryFolder
end

local spawnSpec = LayoutSpec.Spawn
local spawnLoc = roblox.Instance.new("SpawnLocation")
spawnLoc.Name = "MainSpawn"
spawnLoc.Anchored = true
spawnLoc.Neutral = true
spawnLoc.Size = toVec3(spawnSpec.size)
spawnLoc.CFrame = roblox.CFrame.new(toVec3(spawnSpec.position))
spawnLoc.Color = toColor3(spawnSpec.colorRgb)
spawnLoc.Material = roblox.Enum.Material.SmoothPlastic
spawnLoc.TopSurface = roblox.Enum.SurfaceType.Smooth
spawnLoc.BottomSurface = roblox.Enum.SurfaceType.Smooth
spawnLoc.Parent = worldFolder

local stationsFolder = roblox.Instance.new("Folder")
stationsFolder.Name = "BenchmarkStations"
stationsFolder.Parent = worldFolder

for _, st in ipairs(LayoutSpec.BenchmarkStations) do
	local marker = roblox.Instance.new("Part")
	marker.Name = st.id
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.CastShadow = false
	marker.Transparency = 1
	marker.Size = roblox.Vector3.new(1, 1, 1)
	marker.CFrame = roblox.CFrame.lookAt(toVec3(st.position), toVec3(st.lookTarget))
	marker:SetAttribute("PerfBenchmarkStation", true)
	marker:SetAttribute("StationId", st.id)
	marker:SetAttribute("StationTitle", st.title)
	marker:SetAttribute("SweepDeg", st.sweepDeg)
	marker.Parent = stationsFolder
end

if not fs.isDir("build") then
	fs.writeDir("build")
end

local serialized = roblox.serializeModel({ worldFolder })
fs.writeFile("build/World.rbxm", serialized)
worldFolder:Destroy()
