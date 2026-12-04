# Real-Phone Playtest & Visual Sign-Off Checklist

Without local Roblox Studio, **your phone is the authoritative client runtime**. Keep each playtest loop short and actionable:

## Before Asking the User to Open Roblox on Their Phone

1. `bash scripts/verify.sh` is `PASS` (zero lint/type/unit/hot-loop errors).
2. `node scripts/cloud/open-cloud.mjs publish --target test` succeeded and printed a new version number.
3. `node scripts/cloud/open-cloud.mjs test-server` passed on Roblox's cloud server (whenever server or world code changed).

## What to Send the User in Chat (Phone-Width Format)

- Direct 1-tap play link: `https://www.roblox.com/games/<testPlaceId>`
- **2–4 specific checks** (e.g. "1. Tap Play and check spawn lighting. 2. Tap `DEV -> Bench` and confirm FPS >= 55. 3. Tap `DEV -> Console` and share any red lines or screenshot.")

## Release Cutover Sign-Off

1. Run `bash scripts/build-release.sh` and confirm `dist/release.rbxl` strips `DevkitPerfHudGui` and `DevkitMobileToggle` and passes `audit_rbxl.luau`.
2. Ask the user for explicit approval before running `node scripts/cloud/open-cloud.mjs publish --target prod`.
