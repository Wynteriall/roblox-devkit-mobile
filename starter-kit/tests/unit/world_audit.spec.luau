--!strict

local roblox = require("@lune/roblox")
local frktest = require("../vendor/frktest/frktest")
local WorldCompiler = require("../../scripts/world/world_compiler")
local WorldAuditCore = require("../../src/shared/Devkit/WorldAuditCore")

local test = frktest.test
local check = frktest.assert.check

test.suite("WorldAuditCore", function()
	test.case(
		"audits parts, unions, lights, SurfaceGuis, and duplicate MaterialVariants in Lune",
		function()
			local dm = roblox.Instance.new("DataModel")
			local ws = dm:GetService("Workspace")
			local lighting = dm:GetService("Lighting")
			local matSvc = dm:GetService("MaterialService")

			local arena = roblox.Instance.new("Folder")
			arena.Name = "Arena"
			arena.Parent = ws

			local floor = roblox.Instance.new("Part")
			floor.Name = "Floor"
			floor.Anchored = true
			floor.CFrame = roblox.CFrame.new(0, 0, 0)
			floor.Size = roblox.Vector3.new(64, 2, 64)
			floor.Parent = arena

			local att = roblox.Instance.new("Attachment")
			att.Name = "LightMount"
			att.CFrame = roblox.CFrame.new(0, 6, 0)
			att.Parent = floor

			local light = roblox.Instance.new("PointLight")
			light.Shadows = true
			light.Range = 20
			light.Parent = att

			local sg = roblox.Instance.new("SurfaceGui")
			sg.MaxDistance = 0
			sg.PixelsPerStud = 48
			sg.Parent = floor

			local union = roblox.Instance.new("UnionOperation")
			union.Anchored = true
			union.CFrame = roblox.CFrame.new(4, 2, 0)
			union.Parent = arena

			local mv1 = roblox.Instance.new("MaterialVariant")
			mv1.Name = "StoneWall"
			mv1.Parent = matSvc

			local mv2 = roblox.Instance.new("MaterialVariant")
			mv2.Name = "StoneWall2"
			mv2.Parent = matSvc

			local report = WorldAuditCore.runAudit(ws, lighting, matSvc)
			dm:Destroy()

			check.equal(report.parts, 2)
			check.equal(report.unions, 1)
			check.equal(report.lights, 1)
			check.equal(report.shadowLights, 1)
			check.equal(report.unboundedSurfaceGuis, 1)
			check.equal(report.highPpsSurfaceGuis, 1)
			check.equal(#report.duplicateMaterialVariants, 1)
			check.equal(report.overallVerdict, "FAIL")
		end
	)

	test.case(
		"WorldCompiler builds rotated shapes, groups, tags, lights, and mesh proxies cleanly",
		function()
			local worldFolder = WorldCompiler.buildWorldFolder({
				Spawn = {
					position = { x = 0, y = 1.5, z = 0 },
					size = { x = 8, y = 1, z = 8 },
					colorRgb = { 82, 146, 224 },
				},
				Blocks = {
					{
						name = "Ramp",
						shape = "Wedge",
						position = { x = 10, y = 2, z = 0 },
						rotationDeg = { x = 0, y = 90, z = 0 },
						size = { x = 6, y = 4, z = 8 },
						colorRgb = { 120, 130, 140 },
						material = "Concrete",
						group = "Arena",
						tags = { "Climbable" },
					},
					{
						name = "Pillar",
						shape = "Cylinder",
						position = { x = -10, y = 5, z = 0 },
						rotationDeg = { x = 0, y = 0, z = 90 },
						size = { x = 10, y = 3, z = 3 },
						colorRgb = { 180, 170, 160 },
						material = "Marble",
						group = "Arena",
					},
					{
						name = "GoalTrigger",
						position = { x = 0, y = 4, z = -20 },
						size = { x = 8, y = 6, z = 4 },
						colorRgb = { 80, 220, 120 },
						material = "SmoothPlastic",
						transparency = 1,
						canCollide = false,
						canTouch = true,
						group = "Triggers",
						attributes = { IsTrigger = true, GoalId = "Finish" },
					},
				},
				Lights = {
					{
						name = "ArenaLamp",
						kind = "SpotLight",
						position = { x = 0, y = 14, z = 0 },
						colorRgb = { 255, 240, 210 },
						brightness = 1.8,
						range = 28,
						shadows = false,
						angle = 75,
						face = "Bottom",
						group = "Arena",
					},
				},
				Meshes = {
					{
						name = "CrateProp",
						meshId = "rbxassetid://123456",
						position = { x = 4, y = 2, z = 6 },
						rotationDeg = { x = 0, y = 30, z = 0 },
						size = { x = 3, y = 3, z = 3 },
						collisionSize = { x = 3, y = 3, z = 3 },
						group = "Props",
					},
				},
				BenchmarkStations = {
					{
						id = "Overview",
						title = "Overview",
						position = { x = 0, y = 10, z = 25 },
						lookTarget = { x = 0, y = 2, z = 0 },
						sweepDeg = 30,
					},
				},
			})

			local arenaGroup = worldFolder:FindFirstChild("Geometry"):FindFirstChild("Arena")
			check.not_nil(arenaGroup)
			local ramp = arenaGroup:FindFirstChild("Ramp")
			check.not_nil(ramp)
			check.equal(ramp.ClassName, "WedgePart")
			check.equal(#ramp:GetTags(), 1)

			local trigger = worldFolder
				:FindFirstChild("Geometry")
				:FindFirstChild("Triggers")
				:FindFirstChild("GoalTrigger")
			check.not_nil(trigger)
			check.equal(trigger:GetAttribute("IsTrigger"), true)
			check.equal(trigger:GetAttribute("GoalId"), "Finish")

			local crateModel = worldFolder
				:FindFirstChild("Meshes")
				:FindFirstChild("Props")
				:FindFirstChild("CrateProp")
			check.not_nil(crateModel)
			check.not_nil(crateModel:FindFirstChild("CrateProp_Visual"))
			check.not_nil(crateModel:FindFirstChild("CrateProp_Collision"))

			local report = WorldAuditCore.runAudit(worldFolder, nil, nil)
			worldFolder:Destroy()

			check.equal(report.meshParts, 1)
			check.equal(report.lights, 1)
			check.equal(report.shadowLights, 0)
			check.equal(report.decorShadowCasters, 0)
			check.equal(report.decorCanQuery, 0)
			check.equal(report.decorCanTouch, 0)
			check.equal(report.overallVerdict, "PASS")
		end
	)
end)
