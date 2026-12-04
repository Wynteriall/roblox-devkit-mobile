---
name: roblox-dev-loop
description: End-to-end phone-first Roblox Luau implementation loop. Use when authoring --!strict Luau under src/, updating Blink IDLs or Vide/Charm mobile UI, syncing Wally packages, running Frktest Lune unit tests, or deploying and testing on Roblox Open Cloud.
---

# Roblox Dev Loop (Mobile Cloud)

Execute Luau implementation, Linux static/Lune verification, Open Cloud server testing, and Private Test Place deploys autonomously until green.

## 1. Checkpoint & Author on Disk (`src/`, `tests/`)

1. Check `git status` and create a checkpoint commit before large refactors.
2. Author `--!strict` Luau on disk (`src/shared/`, `src/server/`, `src/client/`) using native require-by-string (`./`, `../`, `@shared/`, `@packages/`, `@serverpackages/`).
3. Export `Init(registry)` and `Start()` on Services and Controllers, tag allocations with `debug.setmemorycategory(moduleName)` inside `Init()`, and manage cleanup with `Trove`.
4. Guard dev-only harnesses (`PerfService`, `PerfController`, debug triggers) with `if __DEV_BUILD__ ~= false then` (never bare `if __DEV_BUILD__ then` or `RunService:IsStudio()`). Authorize test-place remotes with `DevAccess.isAuthorizedPlayer(player)`.
5. Place pure game logic in `src/shared/` and group `Frktest` (`0.0.4`) Lune unit tests into cohesive slices under `tests/unit/`.

Consult [luau-stack-and-ui.md](./references/luau-stack-and-ui.md) for Wally/Blink/Vide/Darklua/luau-lsp rules, [open-cloud-deploy-and-test.md](./references/open-cloud-deploy-and-test.md) for Open Cloud commands, and [context7-ids.md](./references/context7-ids.md) for pinned Context7 IDs.

## 2. Tier 1 Static & Unit Verification (Linux VM)

1. On a fresh VM or after changing `wally.toml`, run `bash scripts/sync-packages.sh` (auto-bootstraps missing Roblox CLIs via `scripts/setup-cloud-env.sh`).
2. Run `bash scripts/verify.sh` (checks BOM, `__DEV_BUILD__` guard, Blink freshness, world build, Rojo sourcemap, Selene, StyLua, `luau-lsp --flag:LuauSolverV2=false`, Frktest, hot-loops, and `.rbxl`/`.rbxm` World Audit).
3. If formatting fails, run `stylua src tests scripts/world scripts/perf` and re-run `bash scripts/verify.sh` until it prints `PASS`.

## 3. Open Cloud Preflight, Build, Server Test & Phone Playtest

1. Before the first deploy on a project, run `node scripts/cloud/open-cloud.mjs doctor` to verify CLI tools, `roblox-cloud.json` IDs, `ROBLOX_OPEN_CLOUD_API_KEY`, and Open Cloud connectivity.
2. Publish a dev build to the Private Test Place: `node scripts/cloud/open-cloud.mjs publish --target test` (runs `verify.sh` + `build-dev.sh`, keeping the touch Mobile Dev HUD enabled).
3. When server logic or `LayoutSpec.luau` changes, run `node scripts/cloud/open-cloud.mjs test-server` to verify server startup and `WorldAuditCore` on a real Roblox server before asking the user to tap Play.
4. Give the user the 1-tap play link (`https://www.roblox.com/games/<testPlaceId>`) and a short bulleted phone test checklist (remind them they can tap **`DEV` -> `Console`** in-game to inspect logs).
5. Require explicit user approval before running `node scripts/cloud/open-cloud.mjs publish --target prod` (builds stripped `dist/release.rbxl`).
