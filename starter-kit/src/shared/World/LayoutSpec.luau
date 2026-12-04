--!strict
-- Declarative Git-versioned Layout Spec compiled by scripts/world/build_world.luau
-- into build/World.rbxm and baked into dev.rbxl / release.rbxl by Rojo.

export type Vec3Spec = {
	x: number,
	y: number,
	z: number,
}

export type BlockShape = "Block" | "Ball" | "Cylinder" | "Wedge" | "CornerWedge"

export type BlockSpec = {
	name: string,
	position: Vec3Spec,
	size: Vec3Spec,
	colorRgb: { number },
	material: string,
	rotationDeg: Vec3Spec?,
	shape: BlockShape?,
	transparency: number?,
	reflectance: number?,
	canCollide: boolean?,
	castShadow: boolean?,
	canQuery: boolean?,
	canTouch: boolean?,
	group: string?,
	tags: { string }?,
	attributes: { [string]: any }?,
}

export type LightKind = "PointLight" | "SpotLight"

export type LightSpec = {
	name: string,
	position: Vec3Spec,
	kind: LightKind,
	colorRgb: { number },
	brightness: number,
	range: number,
	shadows: boolean?,
	angle: number?,
	face: string?,
	group: string?,
}

export type MeshSpec = {
	name: string,
	meshId: string,
	textureId: string?,
	position: Vec3Spec,
	rotationDeg: Vec3Spec?,
	size: Vec3Spec,
	colorRgb: { number }?,
	material: string?,
	collisionSize: Vec3Spec?,
	castShadow: boolean?,
	group: string?,
	tags: { string }?,
	attributes: { [string]: any }?,
}

export type StationSpec = {
	id: string,
	title: string,
	position: Vec3Spec,
	lookTarget: Vec3Spec,
	sweepDeg: number,
}

export type SpawnSpec = {
	position: Vec3Spec,
	size: Vec3Spec,
	colorRgb: { number },
}

export type WorldSpec = {
	Spawn: SpawnSpec,
	Blocks: { BlockSpec },
	Lights: { LightSpec }?,
	Meshes: { MeshSpec }?,
	BenchmarkStations: { StationSpec },
}

local LayoutSpec = {}

LayoutSpec.Spawn = {
	position = { x = 0, y = 1.5, z = 0 },
	size = { x = 8, y = 1, z = 8 },
	colorRgb = { 82, 146, 224 },
} :: SpawnSpec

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

LayoutSpec.Lights = {} :: { LightSpec }

LayoutSpec.Meshes = {} :: { MeshSpec }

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
