# Layout Specs, Lighting & Asphalt Cloud Sync

## Git-Owned World Compilation (`LayoutSpec.luau` -> `build/World.rbxm`)

1. Define `Blocks` (with optional `rotationDeg`, `shape`, `transparency`, `group`, `tags`, `attributes`), `Lights` (`PointLight`/`SpotLight`), `Meshes` (`MeshPart` + optional `collisionSize` box proxy), `Spawn`, and `BenchmarkStations` in `src/shared/World/LayoutSpec.luau`.
2. Run `lune run scripts/world/build_world.luau` (powered by `scripts/world/world_compiler.luau`) to generate `build/World.rbxm`.
3. `default.project.json` and `build.project.json` mount `build/World.rbxm` at `Workspace.World` and define `Lighting` + `Atmosphere` declaratively.
4. `scripts/perf/audit_rbxl.luau` audits both `build/World.rbxm` and compiled `dist/*.rbxl` places offline before any cloud publish.

## Lighting & Mobile Budgets

- Prefer `Lighting.GlobalShadows = true` with clean `Atmosphere` and `<= 2` overlapping dynamic shadow-casting lights per station (mobile GPU budget).
- Reuse `5–15` shared `MaterialVariant`s under `MaterialService` (`0` numeric duplicates like `Stone2`).
- Keep `SurfaceGui` instances bounded (`MaxDistance > 0`, `PixelsPerStud <= 35`).

## Asphalt Cloud Sync (`asphalt.toml`)

- **UI / VFX (`assets/ui/`, `assets/vfx/`)**: `bleed = true` (prevents alpha fringe halos).
- **PBR maps (`assets/pbr/`)**: `bleed = false` (preserves tileable normal/roughness edges).
- **Audio & Animations (`assets/audio/`, `assets/animations/`)**: Managed in `asphalt.toml` -> generates typed `src/shared/Generated/Assets/init.luau`.
- Preview changes first with `asphalt sync cloud --dry-run`; ask user approval before running `asphalt sync cloud` (uses `ASPHALT_API_KEY` or `ROBLOX_OPEN_CLOUD_API_KEY`).
