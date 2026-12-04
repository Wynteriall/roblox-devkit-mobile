#!/usr/bin/env bash
# Tier 1 instant offline verification gate for mobile-first Roblox Devkit projects.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PATH="$HOME/.rokit/bin:$PATH"

START_MS="$(node -e 'console.log(Date.now())')"
STEP_COUNT=0

fail_step() {
  local step="$1"
  local msg="$2"
  echo "FAIL [$step]:" >&2
  echo "$msg" >&2
  exit 1
}

run_cli() {
  local step="$1"
  shift
  local out
  if ! out="$("$@" 2>&1)"; then
    fail_step "$step" "$out"
  fi
}

cd "$PROJECT_ROOT"

# 1. UTF-8 BOM + __DEV_BUILD__ guard + plugin link check
STEP_COUNT=$((STEP_COUNT + 3))
if ! node - "$PROJECT_ROOT" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");

const root = process.argv[2];
const skipDirs = new Set([".git", "Packages", "ServerPackages", "dist", "build", ".tools"]);
const bomExts = new Set([
  ".luau", ".lua", ".json", ".toml", ".yml", ".yaml", ".blink", ".sh",
  ".md", ".luaurc", ".gitignore", ".gitattributes"
]);

function walk(dir) {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (skipDirs.has(entry.name)) continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...walk(full));
    else if (entry.isFile()) out.push(full);
  }
  return out;
}

for (const filePath of walk(root)) {
  const rel = path.relative(root, filePath).replace(/\\/g, "/");
  const ext = path.extname(filePath).toLowerCase();
  const base = path.basename(filePath).toLowerCase();
  const buf = fs.readFileSync(filePath);

  if ((bomExts.has(ext) || bomExts.has(base)) && buf.length >= 3 && buf[0] === 0xef && buf[1] === 0xbb && buf[2] === 0xbf) {
    console.error(`FAIL [utf8-bom]: UTF-8 BOM detected in ${rel}`);
    process.exit(1);
  }

  if ((ext === ".luau" || ext === ".lua") && (rel.startsWith("src/") || rel.startsWith("tests/")) && !rel.startsWith("src/shared/Generated/") && !rel.startsWith("tests/vendor/")) {
    const lines = buf.toString("utf8").split(/\r?\n/);
    for (let i = 0; i < lines.length; i++) {
      if (/\bif\s+__DEV_BUILD__\s+then\b/.test(lines[i])) {
        console.error(`FAIL [dev-build-guard]: ${rel}:${i + 1}: use 'if __DEV_BUILD__ ~= false then' so dev builds do not evaluate falsy`);
        process.exit(1);
      }
      if (/\b__STUDIO_DEV__\b/.test(lines[i])) {
        console.error(`FAIL [dev-build-guard]: ${rel}:${i + 1}: legacy __STUDIO_DEV__ found; use __DEV_BUILD__`);
        process.exit(1);
      }
    }
  }
}

const manifestPath = path.join(root, ".agents", "plugins.json");
if (fs.existsSync(manifestPath)) {
  const manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
  const entries = Array.isArray(manifest.entries) ? manifest.entries : [];
  if (entries.length === 0) {
    console.error("FAIL [plugins-link]: .agents/plugins.json has no entries");
    process.exit(1);
  }
  for (const entry of entries) {
    if (!entry.path || !fs.existsSync(entry.path)) {
      console.error(`FAIL [plugins-link]: plugin path does not exist: ${entry.path}`);
      process.exit(1);
    }
  }
}
NODE
then
  exit 1
fi

# 4. Blink IDL freshness check
STEP_COUNT=$((STEP_COUNT + 1))
if [[ ! -f "$PROJECT_ROOT/blink.blink" ]]; then
  fail_step "blink-freshness" "Missing blink.blink at project root"
fi
BLINK_TMP="$(mktemp -d)"
trap 'rm -rf "$BLINK_TMP"' EXIT
cp "$PROJECT_ROOT/blink.blink" "$BLINK_TMP/blink.blink"
(
  cd "$BLINK_TMP"
  run_cli "blink-freshness" blink blink.blink --yes --quiet
)
for net_name in Client.luau Server.luau Types.luau; do
  gen_path="$BLINK_TMP/src/shared/Generated/Net/$net_name"
  committed_path="$PROJECT_ROOT/src/shared/Generated/Net/$net_name"
  if [[ ! -f "$committed_path" ]]; then
    fail_step "blink-freshness" "Missing committed src/shared/Generated/Net/$net_name (run: blink blink.blink --yes)"
  fi
  if ! diff -u <(tr -d '\r' < "$gen_path") <(tr -d '\r' < "$committed_path") >/dev/null 2>&1; then
    fail_step "blink-freshness" "Stale generated file src/shared/Generated/Net/$net_name (re-run: blink blink.blink --yes)"
  fi
done
rm -rf "$BLINK_TMP"
trap - EXIT

# 5. Build world artifact from LayoutSpec so Rojo sourcemap includes compiled world
STEP_COUNT=$((STEP_COUNT + 1))
if [[ -f "$PROJECT_ROOT/scripts/world/build_world.luau" ]]; then
  run_cli "build-world" lune run scripts/world/build_world.luau
fi

# 6. Rojo sourcemap
STEP_COUNT=$((STEP_COUNT + 1))
run_cli "rojo-sourcemap" rojo sourcemap default.project.json --output sourcemap.json --include-non-scripts

# 7. Selene lint
STEP_COUNT=$((STEP_COUNT + 1))
if [[ ! -f "$PROJECT_ROOT/roblox.yml" ]]; then
  fail_step "selene" "Missing roblox.yml (run: bash scripts/sync-packages.sh)"
fi
run_cli "selene" selene src

# 8. StyLua check
STEP_COUNT=$((STEP_COUNT + 1))
run_cli "stylua" stylua --check src tests scripts/world scripts/perf

# 9. luau-lsp analyze (LuauSolverV2=false locked)
STEP_COUNT=$((STEP_COUNT + 1))
if [[ ! -f "$PROJECT_ROOT/.tools/globalTypes.d.luau" ]]; then
  fail_step "luau-lsp" "Missing .tools/globalTypes.d.luau (run: bash scripts/sync-packages.sh)"
fi
run_cli "luau-lsp" luau-lsp analyze \
  --flag:LuauSolverV2=false \
  --sourcemap=sourcemap.json \
  --definitions=.tools/globalTypes.d.luau \
  --definitions=types/devkitGlobals.d.luau \
  src

# 10. Lune Frktest unit tests
STEP_COUNT=$((STEP_COUNT + 1))
run_cli "lune-tests" lune run tests/unit/run.luau

# 11. Hot-loop instrumentation audit
STEP_COUNT=$((STEP_COUNT + 1))
run_cli "audit-hotloops" lune run scripts/perf/audit_hotloops.luau

# 12. Offline .rbxl/.rbxm World Audit
STEP_COUNT=$((STEP_COUNT + 1))
run_cli "audit-rbxl" lune run scripts/perf/audit_rbxl.luau

END_MS="$(node -e 'console.log(Date.now())')"
ELAPSED_MS=$((END_MS - START_MS))
echo "PASS: $STEP_COUNT verify checks green (${ELAPSED_MS} ms)."
