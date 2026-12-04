--!strict
-- Pure Lune compiler translating LayoutSpec tables into a Roblox Workspace.World Folder.

local roblox = require("@lune/roblox")

local LayoutSpec = require("../../src/shared/World/LayoutSpec")

local WorldCompiler = {}

local function toColor3(rgb: { number }?): any
	if not rgb then
		return roblox.Color3.fromRGB(163, 162, 165)
	end
	return roblox.Color3.fromRGB(rgb[1] or 128, rgb[2] or 128, rgb[3] or 128)
end

local function toVec3(v: LayoutSpec.Vec3Spec): any
	return roblox.Vector3.new(v.x, v.y, v.z)
end

local function toCFrame(pos: LayoutSpec.Vec3Spec, rotDeg: LayoutSpec.Vec3Spec?): any
	local cf = roblox.CFrame.new(toVec3(pos))
	if rotDeg then
		cf = cf
			* roblox.CFrame.fromOrientation(
				math.rad(rotDeg.x),
				math.rad(rotDeg.y),
				math.rad(rotDeg.z)
			)
	end
	return cf
end

local function resolveMaterial(name: string?): any
	if name then
		local ok, mat = pcall(function()
			return (roblox.Enum.Material :: any)[name]
		end)
		if ok and mat ~= nil then
			return mat
		end
	end
	return roblox.Enum.Material.SmoothPlastic
end

local function resolveNormalId(name: string?): any
	if name then
		local ok, face = pcall(function()
			return (roblox.Enum.NormalId :: any)[name]
		end)
		if ok and face ~= nil then
			return face
		end
	end
	return roblox.Enum.NormalId.Bottom
end

local function getGroupParent(root: any, groupName: string?): any
	if not groupName or groupName == "" then
		return root
	end
	local existing = root:FindFirstChild(groupName)
	if existing then
		return existing
	end
	local folder = roblox.Instance.new("Folder")
	folder.Name = groupName
	folder.Parent = root
	return folder
end

local function applyTagsAndAttributes(
	inst: any,
	tags: { string }?,
	attributes: { [string]: any }?
): ()
	if tags then
		for _, tag in ipairs(tags) do
			if tag ~= "" then
				inst:AddTag(tag)
			end
		end
	end
	if attributes then
		for key, val in pairs(attributes) do
			inst:SetAttribute(key, val)
		end
	end
end

local function createBlockInstance(shape: LayoutSpec.BlockShape?): any
	if shape == "Wedge" then
		return roblox.Instance.new("WedgePart")
	elseif shape == "CornerWedge" then
		return roblox.Instance.new("CornerWedgePart")
	end

	local part = roblox.Instance.new("Part")
	if shape == "Ball" then
		part.Shape = roblox.Enum.PartType.Ball
	elseif shape == "Cylinder" then
		part.Shape = roblox.Enum.PartType.Cylinder
	else
		part.Shape = roblox.Enum.PartType.Block
	end
	return part
end

function WorldCompiler.buildWorldFolder(spec: LayoutSpec.WorldSpec): any
	local worldFolder = roblox.Instance.new("Folder")
	worldFolder.Name = "World"

	local geometryFolder = roblox.Instance.new("Folder")
	geometryFolder.Name = "Geometry"
	geometryFolder.Parent = worldFolder

	for _, block in ipairs(spec.Blocks) do
		local part = createBlockInstance(block.shape)
		part.Name = block.name
		part.Anchored = true
		part.Size = toVec3(block.size)
		part.CFrame = toCFrame(block.position, block.rotationDeg)
		part.Color = toColor3(block.colorRgb)
		part.Material = resolveMaterial(block.material)

		if block.transparency ~= nil then
			part.Transparency = block.transparency
		end
		if block.reflectance ~= nil then
			part.Reflectance = block.reflectance
		end

		local canCollide = if block.canCollide == nil then true else block.canCollide
		part.CanCollide = canCollide
		part.CastShadow = if block.castShadow == nil then canCollide else block.castShadow
		part.CanQuery = if block.canQuery == nil then canCollide else block.canQuery
		part.CanTouch = if block.canTouch == nil then canCollide else block.canTouch

		applyTagsAndAttributes(part, block.tags, block.attributes)
		part.Parent = getGroupParent(geometryFolder, block.group)
	end

	if spec.Meshes and #spec.Meshes > 0 then
		local meshesFolder = roblox.Instance.new("Folder")
		meshesFolder.Name = "Meshes"
		meshesFolder.Parent = worldFolder

		for _, meshSpec in ipairs(spec.Meshes) do
			local targetParent = getGroupParent(meshesFolder, meshSpec.group)
			local container: any = targetParent

			if meshSpec.collisionSize then
				local model = roblox.Instance.new("Model")
				model.Name = meshSpec.name
				model.Parent = targetParent
				container = model
			end

			local meshPart = roblox.Instance.new("MeshPart")
			meshPart.Name = if meshSpec.collisionSize
				then meshSpec.name .. "_Visual"
				else meshSpec.name
			meshPart.Anchored = true
			meshPart.Size = toVec3(meshSpec.size)
			meshPart.CFrame = toCFrame(meshSpec.position, meshSpec.rotationDeg)
			meshPart.MeshId = meshSpec.meshId
			if meshSpec.textureId and meshSpec.textureId ~= "" then
				meshPart.TextureID = meshSpec.textureId
			end
			if meshSpec.colorRgb then
				meshPart.Color = toColor3(meshSpec.colorRgb)
			end
			meshPart.Material = resolveMaterial(meshSpec.material)
			meshPart.CanCollide = false
			meshPart.CanQuery = false
			meshPart.CanTouch = false
			meshPart.CastShadow = meshSpec.castShadow == true
			meshPart.CollisionFidelity = roblox.Enum.CollisionFidelity.Box
			applyTagsAndAttributes(meshPart, meshSpec.tags, meshSpec.attributes)
			meshPart.Parent = container

			if meshSpec.collisionSize then
				local proxy = roblox.Instance.new("Part")
				proxy.Name = meshSpec.name .. "_Collision"
				proxy.Anchored = true
				proxy.Size = toVec3(meshSpec.collisionSize)
				proxy.CFrame = toCFrame(meshSpec.position, meshSpec.rotationDeg)
				proxy.Transparency = 1
				proxy.CanCollide = true
				proxy.CanQuery = true
				proxy.CanTouch = true
				proxy.CastShadow = false
				proxy.Parent = container
			end
		end
	end

	if spec.Lights and #spec.Lights > 0 then
		local lightsFolder = roblox.Instance.new("Folder")
		lightsFolder.Name = "Lights"
		lightsFolder.Parent = worldFolder

		for _, lightSpec in ipairs(spec.Lights) do
			local mount = roblox.Instance.new("Part")
			mount.Name = lightSpec.name
			mount.Anchored = true
			mount.Size = roblox.Vector3.new(0.5, 0.5, 0.5)
			mount.CFrame = roblox.CFrame.new(toVec3(lightSpec.position))
			mount.Transparency = 1
			mount.CanCollide = false
			mount.CanQuery = false
			mount.CanTouch = false
			mount.CastShadow = false

			local att = roblox.Instance.new("Attachment")
			att.Name = "LightMount"
			att.Parent = mount

			local light: any
			if lightSpec.kind == "SpotLight" then
				light = roblox.Instance.new("SpotLight")
				light.Angle = lightSpec.angle or 60
				light.Face = resolveNormalId(lightSpec.face)
			else
				light = roblox.Instance.new("PointLight")
			end
			light.Name = lightSpec.kind
			light.Color = toColor3(lightSpec.colorRgb)
			light.Brightness = lightSpec.brightness
			light.Range = lightSpec.range
			light.Shadows = lightSpec.shadows == true
			light.Parent = att

			mount.Parent = getGroupParent(lightsFolder, lightSpec.group)
		end
	end

	local spawnSpec = spec.Spawn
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

	for _, st in ipairs(spec.BenchmarkStations) do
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

	return worldFolder
end

return WorldCompiler
