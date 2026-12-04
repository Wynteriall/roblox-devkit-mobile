# Roblox Devkit Rules (Mobile Cloud)

1. **Git owns the entire place**: Author all Luau code under `src/` and `tests/`, declare world geometry and stations in `src/shared/World/LayoutSpec.luau` (compiled to `build/World.rbxm`), and configure `Lighting` in Rojo manifests so `dev.rbxl` and `release.rbxl` build deterministically without Roblox Studio.
2. **Verify before deploy**: Run `bash scripts/verify.sh` after every code or `LayoutSpec.luau` edit (`0` errors) and run `lune run scripts/perf/audit_rbxl.luau` on built `.rbxl` files before publishing.
3. **Cloud-test then phone-playtest**: Keep dev HUD/perf code guarded with `if __DEV_BUILD__ ~= false then` (never bare `if __DEV_BUILD__ then` or `RunService:IsStudio()`). Deploy dev builds with `node scripts/cloud/open-cloud.mjs publish --target test`, run `test-server` when server logic changes, and share the 1-tap play link + what to check on phone.
4. **Strictly $0, lean kits, and external-action gate**: Use only $0 tools and CC0/scrubbed assets, follow the Lean Kit Rule, design touch-first UI (`>= 48x48` targets, `CoreUISafeInsets`), and get explicit user approval before public production publishes (`--target prod`), `upload-mesh`, or `asphalt sync cloud` (`.mp4`/`.mov` video uploads are banned).

Use bundled skills `roblox-dev-loop`, `roblox-world-build`, and `roblox-perf-qa` on demand, and consult workspace `CODING_STANDARDS.md` during `/code-review`.
