# Roblox Devkit (Mobile Cloud)

Shared vocabulary for `roblox-devkit-mobile`, designed to let Antigravity autonomously build, verify, and deploy polished 3D Roblox MVPs in under 1 week at \$0 with zero local PC or Roblox Studio dependency.

## Language

**1-Week MVP**:
A polished 3D core-loop Roblox vertical slice (atmospheric lighting, custom VFX, responsive animations, and mobile-first 60 FPS performance compliance) scoped tightly enough to ship in 5–7 days.
_Avoid_: Prototype, full game, casual loop

**Connector**:
A cloud API or MCP bridge that lets Antigravity interact with external platforms (such as Roblox Open Cloud HTTPS APIs, GitHub, or Context7).
_Avoid_: Integration, plugin, tool

**Toolchain**:
Linux CLI binaries installed inside the cloud VM via Rokit and invoked by Antigravity from bash (`rojo`, `lune`, `selene`, `stylua`, `luau-lsp`, `wally`, `wally-package-types`, `blink`, `darklua`, `asphalt`, plus optional headless `blender`).
_Avoid_: Stack, environment, utilities

**Devkit Plugin**:
A reusable Antigravity customization bundle containing skills, rules, hooks, and subagent definitions that equips Antigravity with mobile-first Roblox discipline workflows and \$0 safety guardrails.
_Avoid_: Prompts, config, instructions

**Starter Kit**:
A pre-wired Roblox project template (`default.project.json`, Linux verification/build scripts, `open-cloud.mjs`, Git-owned `LayoutSpec.luau`, Mobile Dev HUD, `PerfMonitor`, core Luau packages, and baseline modules) cloned on Day 0 of every new 1-Week MVP.
_Avoid_: Boilerplate, repo, scaffold

**Modular Kit**:
A grid-snapped collection of reusable 3D architectural prefabs (walls, floors, arches, pillars, cliffs) exported from headless Blender scripts and assembled cleanly without hand-coded primitive walls.
_Avoid_: Asset pack, model folder, tileset

**Layout Spec**:
A version-controlled Luau data description (`src/shared/World/LayoutSpec.luau`) of geometry, spawn, and **Benchmark Stations** compiled by Lune (`scripts/world/build_world.luau`) into `build/World.rbxm` and baked into `.rbxl` builds.
_Avoid_: Map script, scene file, level code

**Lighting Preset**:
A version-controlled data description of global lighting, atmosphere, cloud, and post-processing mood parameters declared in Rojo manifests or blended at runtime.
_Avoid_: Sky config, mood script, lighting folder

**Audio Sprite**:
A single uploaded audio file packing multiple short sound effects separated by silence and played via timed region slices to conserve upload quota and preload requests.
_Avoid_: Sound sheet, audio atlas, SFX bundle

**Benchmark Station**:
A tagged world anchor (`PerfBenchmarkStation = true`) compiled from **Layout Specs** defining a repeatable camera viewpoint and sampling point for real-phone `DEV -> Bench` and `Next Stn` sweeps.
_Avoid_: Camera bookmark, test point, perf marker

**World Audit**:
An automated offline static inspection (`WorldAuditCore.luau`) of compiled `.rbxm`/`.rbxl` snapshots against structural, lighting, mesh, UI, and mobile budget rules before cloud publishing.
_Avoid_: Map lint, scene check, perf script
