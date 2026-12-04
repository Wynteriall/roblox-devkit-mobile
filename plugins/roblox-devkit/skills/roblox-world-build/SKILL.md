---
name: roblox-world-build
description: Studio-free $0 3D asset, PBR material, and declarative map workflow on Linux. Use when editing LayoutSpec.luau, compiling build/World.rbxm in Lune, authoring headless Blender Modular Kits (.glb) with PNG contact sheets, syncing 2D/audio via Asphalt, or uploading meshes via Open Cloud.
---

# Roblox World Build (Studio-Free Cloud)

Build modular 3D environments, lighting, and assets at **$0** purely from Git, Lune, headless Blender, Asphalt, and Roblox Open Cloud.

## 1. Declarative World & Lighting (Git-Owned)

1. Declare world geometry in `src/shared/World/LayoutSpec.luau`: `Blocks` (supports `rotationDeg`, `shape`: `Block`/`Ball`/`Cylinder`/`Wedge`/`CornerWedge`, `transparency`, `group`, `tags`, `attributes`), `Lights` (`PointLight`/`SpotLight`, default `shadows = false`), `Meshes` (`MeshPart` + optional invisible `collisionSize` box proxy), `Spawn`, and `BenchmarkStations`.
2. Compile the world locally with `lune run scripts/world/build_world.luau` -> `build/World.rbxm` (automatically executed by `verify.sh`, `build-dev.sh`, and `build-release.sh` and embedded into `Workspace.World`).
3. Configure `Lighting` and `Atmosphere` directly in `default.project.json` and `build.project.json` so dev and release places stay identical.
4. See [pbr-asphalt-and-layout-specs.md](./references/pbr-asphalt-and-layout-specs.md) for lighting, `MaterialVariant`, and Asphalt rules.

## 2. Headless Blender 3D Props & Visual Sign-Off on Phone

1. Install headless Blender only when the active MVP needs custom 3D meshes (`bash scripts/setup-cloud-env.sh --with-blender`, per Lean Kit Rule).
2. Author deterministic `bpy` scripts (`blender --background --factory-startup --python <script>.py`) exporting `.glb` at `1 unit = 1 stud`, `Y-up`, bottom-center pivot, single material slot per mesh, `<= 20,000` tris.
3. Render a 4-angle PNG contact sheet (`Eevee`/`Workbench` or `Cycles` CPU) and show it to the user in chat on their phone for visual sign-off *before* consuming Roblox upload quota.
4. Consult [blender-export-and-sanitizer.md](./references/blender-export-and-sanitizer.md) for export flags and invisible `Part` box collision proxy rules.

## 3. $0 Cloud Asset Ingestion (User Approval Required)

1. **2D UI, PBR maps, VFX flipbooks, Audio, `.rbxm` Animations**: Run `asphalt sync cloud --dry-run` first, then get user approval before `asphalt sync cloud` (`bleed = true` for UI/VFX, `bleed = false` for PBR).
2. **3D `.glb`/`.fbx` Meshes**: Get user approval, then upload via `node scripts/cloud/open-cloud.mjs upload-mesh <file.glb> --name <Name>`. It polls the Open Cloud operation and writes the `rbxassetid://...` constant into `src/shared/Generated/Meshes.luau`.
3. Never upload `.mp4`/`.mov` videos (`2,000 Robux` hard ban).
4. Keep every non-colliding decorative part at `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `CastShadow = false` so `WorldAuditCore` stays green.
