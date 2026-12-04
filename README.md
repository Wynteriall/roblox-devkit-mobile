# Roblox Devkit (Mobile Cloud Edition)

Single-source monorepo for building polished **1-Week MVPs** on Roblox at **\$0** directly from your **phone** using Antigravity's Linux VM, Rokit/Lune, and **Roblox Open Cloud** — **no PC or Roblox Studio required**.

> **For Antigravity agents pointed at `Wynteriall/roblox-devkit-mobile`**:
> 1. **Fresh Linux VM** -> run `bash scripts/setup-cloud-env.sh` (installs all 10 pinned Roblox CLIs in parallel; add `--with-blender` only if the MVP needs custom 3D meshes).
> 2. **New 1-Week MVP** -> run `bash scripts/new-mvp.sh --name <slug>` (bundles `scripts/setup-cloud-env.sh` so standalone game repos auto-bootstrap via `bash scripts/sync-packages.sh`).
> 3. **Preflight, Verify & Deploy to Phone** -> run `node scripts/cloud/open-cloud.mjs doctor`, `bash scripts/verify.sh`, `node scripts/cloud/open-cloud.mjs publish --target test`, and `node scripts/cloud/open-cloud.mjs test-server`, then share the 1-tap `https://www.roblox.com/games/<testPlaceId>` link.

---

## How Phone-First Development Works

1. **You direct from your phone** in Antigravity chat.
2. **Antigravity writes code & world specs on Linux** (`src/`, `src/shared/World/LayoutSpec.luau` with shapes/rotation/groups/lights/meshes, `Lighting`), runs `bash scripts/verify.sh` (Selene, StyLua, Luau-LSP, Frktest, hot-loop & `.rbxl` World Audit), and compiles `dist/dev.rbxl`.
3. **Open Cloud tests & deploys automatically** (`scripts/cloud/open-cloud.mjs` or GitHub Actions `.github/workflows/ci-deploy.yml`) straight to your **Private Test Place**.
4. **You tap Play on your phone** — tap the top-right **`DEV`** pill button in-game for 1-tap **Console** (`DevConsoleVisible`), live **Mobile Perf HUD**, **Run Bench**, and **Next Station** teleport.
5. **Release build strips all dev tools** (`scripts/build-release.sh` -> Darklua `__DEV_BUILD__ = false` -> `dist/release.rbxl`), gated behind your explicit approval before `publish --target prod`.

---

## Quick Start (One-Time Setup)

### 1. Bootstrap the Linux Cloud Toolchain

```bash
bash scripts/setup-cloud-env.sh
# Optional (only when an MVP needs headless 3D .glb props + PNG previews):
bash scripts/setup-cloud-env.sh --with-blender
```

### 2. Create Your Private Test Place & Open Cloud Key (on `create.roblox.com`)

1. Use your existing Private Experience (or default starter place) and note its `universeId`, `testPlaceId`, and your `creatorId`.
2. In **Creator Hub -> Open Cloud -> API Keys**, create a free scoped key with:
   - `universe-places:write`
   - `universe.place.luau-execution-session:write` + `read`
   - `asset:read` + `asset:write`
3. Save the key securely in Antigravity credentials (and/or GitHub Actions secret `ROBLOX_OPEN_CLOUD_API_KEY`) — never commit keys to Git.

### 3. Scaffold & Preflight a New 1-Week MVP

```bash
bash scripts/new-mvp.sh \
  --name my-game-slug \
  --creator-id <YOUR_USER_ID> \
  --universe-id <UNIVERSE_ID> \
  --test-place-id <TEST_PLACE_ID>

# Inside the new MVP repo: verify toolchain, IDs, key, and Open Cloud reachability
node scripts/cloud/open-cloud.mjs doctor
```

---

## Repo Layout

- `plugins/roblox-devkit/` — Studio-free Devkit Plugin (`safety-gate.mjs` hook, core rules, 3 mobile cloud skills, `luau-implementer` subagent).
- `starter-kit/` — Self-bootstrapping Lean Core Day-0 Luau/Rojo/Wally/Blink/Vide/Lune template with bundled `scripts/setup-cloud-env.sh`, Git-owned `LayoutSpec.luau` + `world_compiler.luau`, Open Cloud CLI (`doctor`/`publish`/`test-server`/`upload-mesh`/`quotas`), GitHub Actions (`ci-deploy.yml`), and touch-first Mobile Dev HUD.
- `scripts/setup-cloud-env.sh` — Idempotent parallel Linux VM bootstrap for all 10 pinned Roblox CLIs (+ optional `--with-blender`).
- `scripts/new-mvp.sh` — Scaffolds and verifies a new 1-Week MVP on Linux.
- `scripts/link-plugin.sh` — Links `plugins/roblox-devkit` into an MVP's `.agents/plugins.json`.
- `scripts/check-repo.sh` — Automated Linux repo guardrail (UTF-8 no-BOM, JSON, bash syntax, `setup-cloud-env.sh` parity, `__DEV_BUILD__` check, plugin validator, offline `starter-kit/` Luau checks).
- `scripts/test-starter-kit.sh` — End-to-end test (`new-mvp` -> `bootstrap` -> `sync-packages` -> `verify` -> `doctor` -> `build-dev` -> `build-release` -> `audit_rbxl`).
- `scripts/validate-plugin.mjs` — Offline schema + live behavioral test suite for `plugins/roblox-devkit/`.
- `docs/architecture/environment-spec.md` — Canonical mobile cloud architecture spec.
