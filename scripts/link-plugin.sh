#!/usr/bin/env bash
# Links <roblox-devkit-mobile>/plugins into a project's gitignored .agents/plugins.json.
set -euo pipefail

PROJECT_DIR="${1:-}"
if [[ -z "$PROJECT_DIR" ]]; then
  echo "Usage: $0 <project-dir>" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PLUGINS_DIR="$REPO_ROOT/plugins"

if [[ ! -f "$PLUGINS_DIR/roblox-devkit/plugin.json" ]]; then
  echo "FAIL: Missing plugins/roblox-devkit/plugin.json under $PLUGINS_DIR" >&2
  exit 1
fi

mkdir -p "$PROJECT_DIR/.agents"
RESOLVED_PROJECT="$(cd "$PROJECT_DIR" && pwd)"
MANIFEST_PATH="$RESOLVED_PROJECT/.agents/plugins.json"

node -e '
const fs = require("node:fs");
const [manifestPath, pluginsDir] = process.argv.slice(1);
const manifest = {
  entries: [
    {
      path: pluginsDir,
      include_only: ["roblox-devkit"]
    }
  ]
};
fs.writeFileSync(manifestPath, JSON.stringify(manifest, null, 2) + "\n", "utf8");
' "$MANIFEST_PATH" "$PLUGINS_DIR"

echo "PASS: Linked roblox-devkit plugin -> $MANIFEST_PATH"
