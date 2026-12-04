# ADR 0008: Studio-Free Cloud Pipeline & Phone-First Playtesting

- **Status**: Accepted (Supersedes Studio MCP & Windows 11 sections of ADRs 0001, 0005, 0006, 0007 in `roblox-devkit-mobile`)
- **Date**: 2026-12-04

## Context

`roblox-devkit` originally assumed a Windows 11 workstation running PowerShell 5.1, local Roblox Studio MCP (`%LOCALAPPDATA%\Roblox\mcp.bat`), and a local GUI Blender MCP socket (`localhost:9876`). When developing exclusively from a phone via Antigravity's remote Linux VM, neither Windows PowerShell nor local desktop Studio/Blender GUI servers exist.

Furthermore, the original Starter Kit guarded all runtime diagnostics (`PerfController`, `PerfService`, `PerfMonitor`) with `RunService:IsStudio()`, which evaluates to `false` when playing a published Private Test Place on a phone.

## Decision

1. **Linux Cloud Toolchain**: Replace all PowerShell scripts with POSIX/bash scripts (`scripts/*.sh`, `starter-kit/scripts/*.sh`) and bootstrap all 10 pinned Rokit tools natively on Linux via `scripts/setup-cloud-env.sh` (with opt-in `--with-blender` for headless 3D generation + PNG contact sheets).
2. **Roblox Open Cloud Deploy & Headless Server Tests**: Remove local `mcp_config.json` desktop connectors and introduce a zero-dependency Node 22 CLI (`starter-kit/scripts/cloud/open-cloud.mjs`) + optional GitHub Actions workflow (`.github/workflows/ci-deploy.yml`) covering:
   - Place publishing (`--target test` auto-allowed for rapid phone iteration; `--target prod` gated by `safety-gate.mjs` `force_ask`).
   - Headless server tests via Open Cloud Luau Execution API (`test-server`).
   - 3D mesh uploads via Open Cloud Assets API (`upload-mesh`, gated by `force_ask`, hard-banning `.mp4`/`.mov` videos).
3. **Git-Owned World & Lighting**: Invert the PC-only rule banning `"Workspace"` in `default.project.json`. `src/shared/World/LayoutSpec.luau` compiles via Lune (`scripts/world/build_world.luau`) into `build/World.rbxm` and embeds directly into `Workspace.World`, alongside declarative `Lighting` in Rojo manifests.
4. **Phone-First Dev HUD & `__DEV_BUILD__` Dual Builds**:
   - Replace `__STUDIO_DEV__` + `RunService:IsStudio()` with `__DEV_BUILD__ ~= false` + `DevAccess.isAuthorizedPlayer(player)`.
   - Provide `build-dev.sh` (`dist/dev.rbxl` keeping the touch-first Mobile Dev HUD: floating `DEV` pill, 1-tap `DevConsoleVisible`, `Bench` defaulting to `"Mobile"` budgets, `Next Stn` teleport) and `build-release.sh` (`dist/release.rbxl` stripped completely by Darklua).
   - Remove Studio-MCP-only modules (`StudioBridge.luau`, `UiStoryMounter.luau`, `audit_world_studio.luau`, `qa_tour.luau`).

## Consequences

- **Positive**: Full edit -> verify -> server-test -> publish -> playtest cycle runs from a phone at \$0 with zero desktop dependencies; real-phone performance is measured directly on target hardware instead of an unfocused PC viewport.
- **Trade-offs**: Interactive terrain sculpting and Studio-only GUI wizards are replaced by declarative `LayoutSpec.luau`, headless Blender PNG contact sheets, and real-phone visual checks.
