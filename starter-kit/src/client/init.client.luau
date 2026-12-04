--!strict

local PerfController = require("@self/Devkit/PerfController")

-- Register game-specific Controllers from ./Controllers/ here in startup order.
local modules: { { name: string, mod: any } } = {}

if __DEV_BUILD__ ~= false then
	table.insert(modules, { name = "PerfController", mod = PerfController })
end

local registry: { [string]: any } = {}
for _, entry in ipairs(modules) do
	registry[entry.name] = entry.mod
end

for _, entry in ipairs(modules) do
	if type(entry.mod.Init) == "function" then
		entry.mod.Init(registry)
	end
end

for _, entry in ipairs(modules) do
	if type(entry.mod.Start) == "function" then
		entry.mod.Start()
	end
end
