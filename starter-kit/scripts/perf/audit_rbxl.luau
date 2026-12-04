--!strict
-- Offline Lune World Audit runner for compiled .rbxl/.rbxm snapshots.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local WorldAuditCore = require("../../src/shared/Devkit/WorldAuditCore")

local function collectSnapshots(dir: string, out: { string }): ()
	if not fs.isDir(dir) then
		return
	end
	for _, entry in ipairs(fs.readDir(dir)) do
		local full = if dir == "." then entry else dir .. "/" .. entry
		if fs.isFile(full) then
			if string.sub(entry, -5) == ".rbxl" or string.sub(entry, -5) == ".rbxm" then
				table.insert(out, full)
			end
		end
	end
end

local targets: { string } = {}
if #process.args > 0 then
	for _, arg in ipairs(process.args) do
		table.insert(targets, arg)
	end
else
	collectSnapshots(".", targets)
	collectSnapshots("build", targets)
	collectSnapshots("snapshots", targets)
end
table.sort(targets)

if #targets == 0 then
	print("SKIP: no .rbxl/.rbxm snapshots found.")
	process.exit(0)
end

local failed = false
for _, filePath in ipairs(targets) do
	if not fs.isFile(filePath) then
		print("FAIL: snapshot not found: " .. filePath)
		failed = true
		continue
	end

	local raw = fs.readFile(filePath)
	local isModel = string.sub(filePath, -5) == ".rbxm"

	local report
	if isModel then
		local models = roblox.deserializeModel(raw)
		local container = roblox.Instance.new("Folder")
		container.Name = filePath
		for _, inst in ipairs(models) do
			inst.Parent = container
		end
		report = WorldAuditCore.runAudit(container, nil, nil)
		container:Destroy()
	else
		local dm = roblox.deserializePlace(raw)
		report = WorldAuditCore.runAudit(
			dm:GetService("Workspace"),
			dm:GetService("Lighting"),
			dm:GetService("MaterialService")
		)
		dm:Destroy()
	end

	print(string.format("[%s] %s", report.overallVerdict, filePath))
	if report.overallVerdict == "FAIL" then
		print(WorldAuditCore.formatReport(report))
		failed = true
	end
end

if failed then
	process.exit(1)
end
