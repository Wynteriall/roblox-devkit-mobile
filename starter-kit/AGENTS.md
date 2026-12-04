# Project Instructions (Phone-First Cloud Workflow)

- Run `bash scripts/sync-packages.sh` after changing `wally.toml`.
- Run `bash scripts/verify.sh` after every code or `LayoutSpec.luau` edit.
- Run `node scripts/cloud/open-cloud.mjs publish --target test` to deploy a dev build (with Mobile Dev HUD) to your Private Test Place.
- Run `bash scripts/build-release.sh` (or `publish --target prod` with approval) for stripped release builds.
- Follow the linked `roblox-devkit` plugin rules, skills, and `CODING_STANDARDS.md`.
