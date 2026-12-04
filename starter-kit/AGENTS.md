# Project Instructions (Phone-First Cloud Workflow)

- **Fresh VM bootstrap**: Run `bash scripts/sync-packages.sh` (auto-installs all 10 pinned Roblox CLIs via `scripts/setup-cloud-env.sh` if missing, plus Wally packages and Roblox types). Pass `bash scripts/setup-cloud-env.sh --with-blender` only if the MVP needs custom 3D meshes.
- **Day-0 Open Cloud preflight**: Run `node scripts/cloud/open-cloud.mjs doctor` to validate `roblox-cloud.json` IDs, `ROBLOX_OPEN_CLOUD_API_KEY`, and Open Cloud connectivity before the first deploy.
- **Verify after every edit**: Run `bash scripts/verify.sh` after every code or `src/shared/World/LayoutSpec.luau` change (`0` errors).
- **Deploy & test on phone**: Run `node scripts/cloud/open-cloud.mjs publish --target test`, then `node scripts/cloud/open-cloud.mjs test-server` when server/world code changes, and share the 1-tap `https://www.roblox.com/games/<testPlaceId>` link.
- **Standalone guardrails**: Author `--!strict` Luau per `CODING_STANDARDS.md`; guard dev-only code with `if __DEV_BUILD__ ~= false then` (never bare `if __DEV_BUILD__ then` or `RunService:IsStudio()`); stay strictly \$0 (never upload `.mp4`/`.mov` videos); require explicit user approval before `publish --target prod`, `upload-mesh`, or `asphalt sync cloud`.
- **Optional Devkit Plugin**: If the sibling `roblox-devkit-mobile` repo is present, link full plugin skills/hooks via `bash ../roblox-devkit-mobile/scripts/link-plugin.sh .`.
