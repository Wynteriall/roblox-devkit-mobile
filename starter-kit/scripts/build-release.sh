#!/usr/bin/env bash
# Processes src/ with Darklua (__DEV_BUILD__ = false) into dist/src and builds dist/release.rbxl.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PATH="$HOME/.rokit/bin:$PATH"

cd "$PROJECT_ROOT"
rm -rf dist/src dist/release.rbxl
mkdir -p dist

if [[ -f "$PROJECT_ROOT/scripts/world/build_world.luau" ]]; then
  lune run scripts/world/build_world.luau
fi

darklua process --config darklua.release.json src dist/src

# Verify dev-only markers were completely stripped from dist/src
node - "$PROJECT_ROOT/dist/src" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");

const root = process.argv[2];
const markers = ["DevkitPerfHudGui", "DevkitMobileToggle"];

function walk(dir) {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...walk(full));
    else if (entry.isFile() && full.endsWith(".luau")) out.push(full);
  }
  return out;
}

for (const file of walk(root)) {
  const txt = fs.readFileSync(file, "utf8");
  for (const m of markers) {
    if (txt.includes(m)) {
      console.error(`FAIL [strip-check]: dev marker '${m}' remained in ${path.relative(root, file)}`);
      process.exit(1);
    }
  }
}
NODE

rojo build build.project.json --output dist/release.rbxl
lune run scripts/perf/audit_rbxl.luau dist/release.rbxl

SIZE_KB="$(node -e 'const fs=require("node:fs"); console.log((fs.statSync("dist/release.rbxl").size/1024).toFixed(1));')"
echo "PASS: release build ready at dist/release.rbxl (${SIZE_KB} KB, dev harnesses stripped)."
