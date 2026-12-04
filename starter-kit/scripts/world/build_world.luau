--!strict
-- Compiles src/shared/World/LayoutSpec.luau into build/World.rbxm for Studio-free Rojo builds.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local LayoutSpec = require("../../src/shared/World/LayoutSpec")
local WorldCompiler = require("./world_compiler")

local worldFolder = WorldCompiler.buildWorldFolder(LayoutSpec)

if not fs.isDir("build") then
	fs.writeDir("build")
end

local serialized = roblox.serializeModel({ worldFolder })
fs.writeFile("build/World.rbxm", serialized)
worldFolder:Destroy()
