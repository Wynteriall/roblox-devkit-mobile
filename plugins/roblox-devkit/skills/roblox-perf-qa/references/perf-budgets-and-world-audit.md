# Mobile Performance Budgets & World Audit (`WorldAuditCore`)

## Budget Tiers (`PerfBudget.luau`)

`PerfController` automatically selects the **`Mobile`** tier when `UserInputService.TouchEnabled` is `true` (and `HighPC` on desktop).

### Key Mobile Targets
- **Frame time**: `p50 <= 16.7 ms` (60 FPS), `p95 <= 22 ms`, `p99 <= 33.3 ms`.
- **Drawcalls**: Keep Scene drawcalls lean (`<= 300` warn on Mobile) by instancing shared meshes and limiting unique materials (`5–15` shared `MaterialVariant`s).
- **Dynamic Lights**: Keep overlapping shadow-casting lights `<= 2` per Benchmark Station.
- **Script hot loops**: Keep worst `PerfMonitor` scope `p95 <= 1.0 ms`.
- **Memory**: Watch `Stats:GetTotalMemoryUsageMb()` in the Mobile Dev HUD (`<= 900 MB` safe envelope for mid/low-end phones).

## Offline World Audit (`audit_rbxl.luau`)

Runs automatically on `build/World.rbxm` during `verify.sh` and on `dist/dev.rbxl` + `dist/release.rbxl` during build scripts:
- Flags unanchored static parts, legacy `UnionOperation`s, unoptimized decor (`CanCollide = false` with `CastShadow`/`CanQuery`/`CanTouch` still `true`), unbounded `SurfaceGui`s (`MaxDistance == 0`), high `PixelsPerStud`, excessive particle rates, and duplicate `MaterialVariant` names.
