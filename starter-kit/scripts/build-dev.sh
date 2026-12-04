#!/usr/bin/env bash
# Builds dist/dev.rbxl for Private Test Place playtesting on phone (keeps Mobile Dev HUD active).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PATH="$HOME/.rokit/bin:$PATH"

cd "$PROJECT_ROOT"
mkdir -p dist

if [[ -f "$PROJECT_ROOT/scripts/world/build_world.luau" ]]; then
  lune run scripts/world/build_world.luau
fi

rojo build default.project.json --output dist/dev.rbxl
lune run scripts/perf/audit_rbxl.luau dist/dev.rbxl

SIZE_KB="$(node -e 'const fs=require("node:fs"); console.log((fs.statSync("dist/dev.rbxl").size/1024).toFixed(1));')"
echo "PASS: dev build ready at dist/dev.rbxl (${SIZE_KB} KB, mobile dev HUD enabled)."
