# Roblox Devkit (Mobile Cloud) — Architecture Spec

> **Status**: Active (**Studio-Free, Phone-First** architecture; supersedes Windows 11 + local Studio MCP assumptions via [ADR 0008](../adr/0008-studio-free-cloud-and-phone-first-workflow.md)).
> **Vocabulary**: All bolded domain terms follow [GLOSSARY.md](../../GLOSSARY.md).
> **Standing Constraints**: Roblox only · Strictly **\$0** budget · Agent-first, human-sign-off on phone · Linux VM (bash + Node 22) · Optimized to ship a polished **1-Week MVP** without Roblox Studio.

---

## 0. Lean Kit & Graduation Rule

Apply the **Roblox Reuse Ladder** to `roblox-devkit-mobile` itself: **only install or build kits, tools, skills, subagents, hooks, packages, and `Devkit/` modules once a real 1-Week MVP actually needs them.**

- **Included now (Lean Core)**: Minimal **Devkit Plugin** (always-on `rules/AGENTS.md`, `safety-gate.mjs` hook, 3 core skills, 1 disk-only subagent) + minimal **Starter Kit** (Linux scripts, `open-cloud.mjs`, GitHub Actions `ci-deploy.yml`, Git-owned `LayoutSpec.luau` + `build_world.luau`, `DevAccess`, `PerfMonitor`/`PerfBudget`/`PerfUtil`/`WorldAuditCore`, `PerfService`, touch-first Mobile Dev HUD in `PerfController`, `DataService`, `Theme`, `CODING_STANDARDS.md`, and `init.server`/`init.client`).
- **Opt-in / Graduate later**: Headless Blender (`--with-blender`), PBR/Audio/VFX/Animation pillar modules and scripts live in the graduation backlog until a shipped MVP proves them.

---

## 1. Repository Layout

```text
roblox-devkit-mobile/
├── .gitattributes                         # LF everywhere
├── .githooks/pre-commit                   # Runs ./scripts/check-repo.sh
├── .github/workflows/ci.yml               # ubuntu-latest repo guardrails
├── GLOSSARY.md                            # Canonical domain vocabulary
├── AGENTS.md                              # Repo-level authoring constraints
├── docs/
│   ├── architecture/environment-spec.md   # This specification
│   ├── adr/                               # ADRs 0001–0008 (0008 = mobile cloud cutover)
│   └── research/                          # Primary-source research reports 01–07
├── plugins/roblox-devkit/                 # Layer 3: Studio-free Devkit Plugin
├── starter-kit/                           # Layer 4: Phone-first Day-0 Starter Kit
└── scripts/
    ├── setup-cloud-env.sh                 # Layer 2: Idempotent Linux Rokit (+ opt-in Blender) bootstrap
    ├── check-repo.sh                      # Automated Linux guardrail
    ├── new-mvp.sh                         # Scaffolds & verifies a new 1-Week MVP
    ├── link-plugin.sh                     # Writes gitignored .agents/plugins.json
    ├── test-starter-kit.sh                # Full end-to-end starter-kit smoke test
    └── validate-plugin.mjs                # Plugin schema + safety-gate behavioral test suite
```

---

## 2. Layer 1 — Cloud Connectors & Security Boundaries

- **Roblox Open Cloud CLI (`starter-kit/scripts/cloud/open-cloud.mjs`)**: Zero-dependency Node 22 client using `ROBLOX_OPEN_CLOUD_API_KEY` (stored in Antigravity secure credentials / GitHub Actions secrets — never committed).
  - `doctor`: Read-only preflight validating all 10 local CLIs, `roblox-cloud.json` IDs, `ROBLOX_OPEN_CLOUD_API_KEY`, and Open Cloud connectivity/scopes (`--dry-run` skips network calls).
  - `publish --target test`: Builds `dist/dev.rbxl` (Mobile Dev HUD enabled) and uploads to your Private Test Place (`POST /universes/v1/{universeId}/places/{placeId}/versions?versionType=Published`).
  - `publish --target prod`: Builds stripped `dist/release.rbxl` and requires explicit user approval (`safety-gate.mjs` `force_ask`).
  - `test-server`: Executes `scripts/cloud/smoke_test.luau` (or any custom test script) on Roblox's cloud servers via Open Cloud Luau Execution API.
  - `upload-mesh`: Uploads headless Blender `.glb`/`.fbx`/`.rbxm` via Open Cloud Assets API (`assetType: "Model"`, user approval required) and updates `src/shared/Generated/Meshes.luau`. Hard-denies `.mp4`/`.mov` videos (`2,000 Robux`).
  - `quotas`: Queries remaining free monthly asset quotas.
- **`Asphalt 2.0.2`**: Uploads 2D UI, PBR, VFX, audio, and `.rbxm` animations via Open Cloud (`asphalt sync cloud`, gated by `force_ask`).
- **Global `context7` MCP**: Free tier (`1,000` calls/month) with pinned library IDs in `plugins/roblox-devkit/skills/roblox-dev-loop/references/context7-ids.md`.
- **Removed PC Connectors**: Local `roblox-devkit_studio` (`mcp.bat`) and GUI `roblox-devkit_blender` (`localhost:9876`) are removed completely.

---

## 3. Layer 2 — Linux Cloud Toolchain (`scripts/setup-cloud-env.sh`)

`scripts/setup-cloud-env.sh` (also bundled into every scaffolded MVP at `starter-kit/scripts/setup-cloud-env.sh` and auto-invoked by `scripts/sync-packages.sh`) downloads all 10 pinned tools in parallel from direct GitHub Release URLs into `~/.rokit/bin` (matching `starter-kit/rokit.toml`, bypassing `api.github.com` rate limits):

`rojo@7.7.1`, `lune@0.11.1`, `selene@0.32.0`, `stylua@2.6.0`, `luau-lsp@1.70.1`, `wally@0.3.2`, `wally-package-types@1.7.0`, `blink@0.18.9`, `darklua@0.19.0`, `asphalt@2.0.2`.

Pass `--with-blender` only when an MVP needs headless Blender (`blender --background --python ...`) to generate `.glb` props + 4-angle PNG contact sheets for phone sign-off.

---

## 4. Layer 3 — Mobile Cloud Devkit Plugin (`plugins/roblox-devkit/`)

- **`rules/AGENTS.md`** (`<30` lines): Git-owned places, verify-before-deploy, cloud-test-then-phone-playtest, \$0 + mobile-first UI + external-action gate.
- **`hooks.json` + `scripts/hooks/safety-gate.mjs`**: Narrow matcher `call_mcp_tool|run_command`; hard-denies `.mp4`/`.mov` video uploads and paid AI media calls; `force_ask` on `publish --target prod`, `upload-mesh`, `asphalt sync cloud`, and `git push --force`; passes `doctor`, `publish --target test`, and `--dry-run` through cleanly.
- **3 Core Skills** (`<100` lines each + `references/`): `roblox-dev-loop`, `roblox-world-build`, `roblox-perf-qa`.
- **Core Subagent**: `agents/luau-implementer.md` (disk-only Luau/Lune worker running `bash scripts/verify.sh`).

---

## 5. Layer 4 — Phone-First Starter Kit (`starter-kit/`)

### 5.1 Studio-Free World & Lighting Ownership

- `src/shared/World/LayoutSpec.luau` declares static geometry (`Blocks` with optional `rotationDeg`, `shape` (`Block`/`Ball`/`Cylinder`/`Wedge`/`CornerWedge`), `transparency`, `group`, `tags`, `attributes`), `Lights` (`PointLight`/`SpotLight`), `Meshes` (`MeshPart` + optional invisible box `collisionSize` proxy), `SpawnLocation`, and `BenchmarkStations`.
- `scripts/world/build_world.luau` + `scripts/world/world_compiler.luau` compile `LayoutSpec.luau` into `build/World.rbxm` via Lune.
- `default.project.json` and `build.project.json` mount `build/World.rbxm` into `Workspace.World` and configure `Lighting` + `Atmosphere` declaratively.
- `scripts/perf/audit_rbxl.luau` audits `build/World.rbxm`, `dist/dev.rbxl`, and `dist/release.rbxl` offline before upload.

### 5.2 `__DEV_BUILD__` Dual-Build Stripping & Phone Dev HUD

- **Why `__DEV_BUILD__` instead of `RunService:IsStudio()`**: On a phone inside a Private Test Place, `RunService:IsStudio()` is `false`. Guarding dev code with `if __DEV_BUILD__ ~= false then` + `DevAccess.isAuthorizedPlayer(player)` lets the Mobile Dev HUD run on your phone in `dist/dev.rbxl`, while `scripts/build-release.sh` runs Darklua (`darklua.release.json`) to inject `__DEV_BUILD__ = false` and completely dead-code-strip `DevkitPerfHudGui` and `DevkitMobileToggle` from `dist/release.rbxl`.
- **Touch-First Mobile Dev HUD (`PerfController.luau`)**: Floating **`DEV`** pill in `CoreUISafeInsets` opens a phone-width drawer with 1-tap **Console** (`StarterGui:SetCore("DevConsoleVisible", ...)`), **Bench** (auto-selecting `"Mobile"` tier when `UserInputService.TouchEnabled`), **Next Stn** teleport, and live FPS/memory/drawcall telemetry.
- **Safe Test DataStores (`DataService.luau`)**: Automatically prefixes DataStore names with `Dev_` when `__DEV_BUILD__ ~= false` so phone testing never pollutes production player data.

### 5.3 Tier 1 Offline Verification (`scripts/verify.sh`)

1. UTF-8 no-BOM guard
2. `__DEV_BUILD__` guard check (bans bare `if __DEV_BUILD__ then` and legacy Studio-only dev globals)
3. `.agents/plugins.json` link health check (when present)
4. `blink` IDL freshness check
5. `lune run scripts/world/build_world.luau`
6. `rojo sourcemap default.project.json --output sourcemap.json --include-non-scripts`
7. `selene src` (`std = "roblox+devkit"`)
8. `stylua --check src tests scripts/world scripts/perf`
9. `luau-lsp analyze --flag:LuauSolverV2=false --sourcemap=sourcemap.json --definitions=.tools/globalTypes.d.luau --definitions=types/devkitGlobals.d.luau src`
10. `lune run tests/unit/run.luau` (`frktest@0.0.4`)
11. `lune run scripts/perf/audit_hotloops.luau`
12. `lune run scripts/perf/audit_rbxl.luau`
