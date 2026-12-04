# Open Cloud Deploy & Headless Server Testing

All cloud actions use `scripts/cloud/open-cloud.mjs` (zero npm dependencies, Node 22 built-in `fetch`) and read non-secret IDs from `roblox-cloud.json` plus the secret API key from `ROBLOX_OPEN_CLOUD_API_KEY`.

## Required Open Cloud API Key Scopes (Creator Hub)

Create one scoped API key on `create.roblox.com` -> **Open Cloud -> API Keys**:
- `universe-places:write` (publish `.rbxl` to your Private Test Place / Production Place)
- `universe.place.luau-execution-session:write` + `read` (run headless server tests via Luau Execution API)
- `asset:read` + `asset:write` (upload `.glb`/`.fbx` meshes and run `asphalt sync cloud`)

Store the key in Antigravity's secure credential store (or GitHub Actions repository secret `ROBLOX_OPEN_CLOUD_API_KEY`) — **never** commit keys to Git.

## Commands

- **Day-0 Preflight Check (Read-Only, Zero Quota)**:
  `node scripts/cloud/open-cloud.mjs doctor` (or add `--dry-run` for offline config/CLI verification)
- **Publish Private Test Build (keeps Mobile Dev HUD)**:
  `node scripts/cloud/open-cloud.mjs publish --target test`
- **Publish Production Build (stripped `release.rbxl` — ask user first)**:
  `node scripts/cloud/open-cloud.mjs publish --target prod`
- **Run Headless Server Smoke Test on Real Roblox Engine**:
  `node scripts/cloud/open-cloud.mjs test-server [scripts/cloud/smoke_test.luau]`
- **Upload Headless Blender 3D Mesh (ask user first)**:
  `node scripts/cloud/open-cloud.mjs upload-mesh assets/exports/prop.glb --name PropName`
- **Check Remaining Monthly Asset Quota**:
  `node scripts/cloud/open-cloud.mjs quotas`
- **Dry-Run Any Command (Zero API Calls)**:
  Add `--dry-run` to inspect URLs and payloads safely.

## Phone Playtest Feedback Loop

1. After `publish --target test`, give the user the direct game URL (`https://www.roblox.com/games/<testPlaceId>`).
2. In the Roblox mobile app, the user taps **DEV** (top-right safe area) -> **Console** to view client/server logs, **Bench** to run a station sweep, or **Next Stn** to cycle viewpoints.
3. For server-only bugs, iterate with `test-server` before asking the user to reopen the app.
