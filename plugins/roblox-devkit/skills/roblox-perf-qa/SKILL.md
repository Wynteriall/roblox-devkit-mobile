---
name: roblox-perf-qa
description: 3-tier Studio-free Roblox performance auditing and mobile QA workflow. Use when running offline WorldAuditCore (.rbxl/.rbxm), hot-loop scans, Open Cloud Luau Execution server tests, or phone-side Mobile Dev HUD benchmarks.
---

# Roblox Perf & QA (Mobile Cloud)

Keep every 1-Week MVP smooth at **60 FPS on phones** across 3 Studio-free QA tiers.

## 1. Tier 1 — Offline Linux CLI Gate (`verify.sh`)

1. Run `bash scripts/verify.sh` (`< 2 s`).
2. Confirm `scripts/perf/audit_hotloops.luau` reports `0` uninstrumented hot loops across `src/{client,server,shared}` (every `RunService`/polling loop uses `PerfMonitor.wrapDt`/`scope` or `-- perf-ignore: <reason>`).
3. Build and audit compiled places (`bash scripts/build-dev.sh` and `bash scripts/build-release.sh` both execute `lune run scripts/perf/audit_rbxl.luau` automatically).
4. See [perf-budgets-and-world-audit.md](./references/perf-budgets-and-world-audit.md) for Mobile vs PC thresholds.

## 2. Tier 2 — Open Cloud Headless Server Verification

1. After publishing a dev build (`node scripts/cloud/open-cloud.mjs publish --target test`), run:
   `node scripts/cloud/open-cloud.mjs test-server`
2. Verify `scripts/cloud/smoke_test.luau` (plus any custom MVP integration scripts) exits `PASS` with `0` errors on Roblox's real server runtime before asking the user to playtest.

## 3. Tier 3 — Real-Phone Playtest & Mobile Dev HUD

1. Share the 1-tap Private Test Place link (`https://www.roblox.com/games/<testPlaceId>`) and a short test list (2–4 items).
2. On their phone, the user taps the top-right **`DEV`** pill button (`DevkitMobileToggle`) to open the Mobile Dev HUD:
   - **Console**: Toggles Roblox's Developer Console (`StarterGui:SetCore("DevConsoleVisible", ...)`) for instant client/server error checks.
   - **Bench**: Runs `PerfController.runBenchmark()` using `"Mobile"` tier budgets automatically when `UserInputService.TouchEnabled`, printing the verdict summary to Console.
   - **Next Stn**: Teleports across `LayoutSpec.BenchmarkStations` to inspect lighting, framing, and FPS.
3. Before public launch, run `bash scripts/build-release.sh` (verifies `DevkitPerfHudGui` and `DevkitMobileToggle` are stripped) and get user approval for `publish --target prod`. See [playtest-qa-and-visual-capture.md](./references/playtest-qa-and-visual-capture.md).
