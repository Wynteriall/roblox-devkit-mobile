--!strict
-- Declarative Git-versioned Layout Spec compiled by scripts/world/build_world.luau
-- into build/World.rbxm and baked into dev.rbxl / release.rbxl by Rojo.

export type Vec3Spec = {
	x: number,
	y: number,
	z: number,
}

export type BlockSpec = {
	name: string,
	position: Vec3Spec,
	size: Vec3Spec,
	colorRgb: { number },
	material: string,
	canCollide: boolean?,
	castShadow: boolean?,
}

export type StationSpec = {
	id: string,
	title: string,
	position: Vec3Spec,
	lookTarget: Vec3Spec,
	sweepDeg: number,
}

local LayoutSpec = {}

LayoutSpec.Spawn = {
	position = { x = 0, y = 1.5, z = 0 },
	size = { x = 8, y = 1, z = 8 },
	colorRgb = { 82, 146, 224 },
}

LayoutSpec.Blocks = {
	{
		name = "StarterFloor",
		position = { x = 0, y = 0, z = 0 },
		size = { x = 128, y = 2, z = 128 },
		colorRgb = { 92, 102, 118 },
		material = "SmoothPlastic",
		canCollide = true,
		castShadow = false,
	},
} :: { BlockSpec }

LayoutSpec.BenchmarkStations = {
	{
		id = "SpawnOverview",
		title = "Spawn Overview",
		position = { x = 0, y = 10, z = 28 },
		lookTarget = { x = 0, y = 2, z = 0 },
		sweepDeg = 30,
	},
} :: { StationSpec }

return table.freeze(LayoutSpec)
