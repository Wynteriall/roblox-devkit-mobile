--!strict
-- Headless Roblox server smoke test executed via Open Cloud Luau Execution API.
-- Verifies world compilation, Lighting, core Devkit modules, and zero startup assertions.

local Lighting = game:GetService("Lighting")
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared", 10)
assert(Shared, "Missing ReplicatedStorage.Shared")

local Devkit = Shared:WaitForChild("Devkit", 10)
assert(Devkit, "Missing ReplicatedStorage.Shared.Devkit")

local worldFolder = workspace:FindFirstChild("World")
assert(worldFolder, "Missing Workspace.World compiled from LayoutSpec")

local spawnLoc = worldFolder:FindFirstChildWhichIsA("SpawnLocation", true)
assert(spawnLoc, "Missing SpawnLocation in Workspace.World")

local worldAuditModule = Devkit:FindFirstChild("WorldAuditCore")
assert(worldAuditModule and worldAuditModule:IsA("ModuleScript"), "Missing WorldAuditCore")

local WorldAuditCore = require(worldAuditModule) :: any
local report = WorldAuditCore.runAudit(workspace, Lighting, MaterialService)
print(WorldAuditCore.formatReport(report))
assert(report.overallVerdict ~= "FAIL", "WorldAuditCore returned FAIL on cloud server")

print("PASS: Cloud server smoke test green.")
return {
	verdict = report.overallVerdict,
	parts = report.parts,
	lights = report.lights,
}
