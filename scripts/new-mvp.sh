#!/usr/bin/env bash
# Scaffolds a new phone-first 1-Week MVP from starter-kit/ on Linux.
set -euo pipefail

NAME=""
PARENT_DIR=""
TARGET_DIR=""
IN_PLACE=0
CREATOR_ID="${ROBLOX_CREATOR_ID:-0}"
UNIVERSE_ID="${ROBLOX_UNIVERSE_ID:-0}"
TEST_PLACE_ID="${ROBLOX_TEST_PLACE_ID:-0}"
WALLY_SCOPE="${ROBLOX_WALLY_SCOPE:-devkit}"
SKIP_GIT_INIT=0
SKIP_VERIFY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --name) NAME="$2"; shift 2 ;;
    --parent-dir) PARENT_DIR="$2"; shift 2 ;;
    --target-dir) TARGET_DIR="$2"; shift 2 ;;
    --in-place) IN_PLACE=1; shift ;;
    --creator-id) CREATOR_ID="$2"; shift 2 ;;
    --universe-id) UNIVERSE_ID="$2"; shift 2 ;;
    --test-place-id) TEST_PLACE_ID="$2"; shift 2 ;;
    --wally-scope) WALLY_SCOPE="$2"; shift 2 ;;
    --skip-git-init) SKIP_GIT_INIT=1; shift ;;
    --skip-verify) SKIP_VERIFY=1; shift ;;
    -h|--help)
      echo "Usage: $0 --name <slug> [--parent-dir DIR | --target-dir DIR --in-place] [--creator-id ID] [--universe-id ID] [--test-place-id ID] [--wally-scope SCOPE] [--skip-git-init] [--skip-verify]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
STARTER_KIT_DIR="$REPO_ROOT/starter-kit"
export PATH="$HOME/.rokit/bin:$PATH"

if [[ -n "$TARGET_DIR" && -z "$NAME" ]]; then
  NAME="$(basename "$TARGET_DIR" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g')"
fi

if [[ -z "$NAME" || ! "$NAME" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
  echo "FAIL: Invalid or missing --name '$NAME'. Use lowercase kebab-case (e.g. my-game)." >&2
  exit 1
fi

if [[ ! "$WALLY_SCOPE" =~ ^[a-z0-9_-]+$ ]]; then
  echo "FAIL: Invalid --wally-scope '$WALLY_SCOPE'." >&2
  exit 1
fi

if [[ -n "$TARGET_DIR" ]]; then
  if [[ -e "$TARGET_DIR" ]]; then
    if [[ "$IN_PLACE" -ne 1 ]]; then
      echo "FAIL: Target directory exists: $TARGET_DIR (pass --in-place to use it)" >&2
      exit 1
    fi
    if [[ -e "$TARGET_DIR/default.project.json" || -e "$TARGET_DIR/src" ]]; then
      echo "FAIL: Target directory already looks initialized: $TARGET_DIR" >&2
      exit 1
    fi
  else
    mkdir -p "$TARGET_DIR"
  fi
  RESOLVED_TARGET="$(cd "$TARGET_DIR" && pwd)"
else
  if [[ -z "$PARENT_DIR" ]]; then
    PARENT_DIR="$(dirname "$REPO_ROOT")"
  fi
  mkdir -p "$PARENT_DIR"
  CANDIDATE="$PARENT_DIR/$NAME"
  if [[ -e "$CANDIDATE" && "$IN_PLACE" -ne 1 ]]; then
    echo "FAIL: Target directory exists: $CANDIDATE (pass --in-place to use it)" >&2
    exit 1
  fi
  mkdir -p "$CANDIDATE"
  RESOLVED_TARGET="$(cd "$CANDIDATE" && pwd)"
fi

echo "Scaffolding mobile-first MVP '$NAME' at $RESOLVED_TARGET..."

# Copy starter-kit excluding generated/local-only directories and files
node - "$STARTER_KIT_DIR" "$RESOLVED_TARGET" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");

const [srcDir, dstDir] = process.argv.slice(2);
const excludeDirs = new Set([".git", "Packages", "ServerPackages", "dist", ".tools"]);
const excludeFiles = new Set(["sourcemap.json", "roblox.yml", "wally.lock", "plugins.json"]);

function copyTree(src, dst) {
  fs.mkdirSync(dst, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    if (entry.isDirectory()) {
      if (excludeDirs.has(entry.name)) continue;
      copyTree(path.join(src, entry.name), path.join(dst, entry.name));
    } else if (entry.isFile()) {
      if (excludeFiles.has(entry.name)) continue;
      const srcFile = path.join(src, entry.name);
      const dstFile = path.join(dst, entry.name);
      fs.copyFileSync(srcFile, dstFile);
      fs.chmodSync(dstFile, fs.statSync(srcFile).mode);
    }
  }
}

copyTree(srcDir, dstDir);
NODE

bash "$REPO_ROOT/scripts/link-plugin.sh" "$RESOLVED_TARGET"

# Inject project slug, wally scope, creatorId, universeId, testPlaceId
node - "$RESOLVED_TARGET" "$NAME" "$WALLY_SCOPE" "$CREATOR_ID" "$UNIVERSE_ID" "$TEST_PLACE_ID" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");

const [root, name, scope, creatorId, universeId, testPlaceId] = process.argv.slice(2);

for (const proj of ["default.project.json", "build.project.json"]) {
  const p = path.join(root, proj);
  const txt = fs.readFileSync(p, "utf8").replace('"name": "roblox-mvp"', `"name": "${name}"`);
  fs.writeFileSync(p, txt, "utf8");
}

const wallyPath = path.join(root, "wally.toml");
const wallyTxt = fs.readFileSync(wallyPath, "utf8").replace(/name\s*=\s*"[^"]+"/, `name = "${scope}/${name}"`);
fs.writeFileSync(wallyPath, wallyTxt, "utf8");

const asphaltPath = path.join(root, "asphalt.toml");
const asphaltTxt = fs.readFileSync(asphaltPath, "utf8").replace(/^id\s*=\s*\d+/m, `id = ${Number(creatorId) || 0}`);
fs.writeFileSync(asphaltPath, asphaltTxt, "utf8");

const cloudPath = path.join(root, "roblox-cloud.json");
if (fs.existsSync(cloudPath)) {
  const cfg = JSON.parse(fs.readFileSync(cloudPath, "utf8"));
  cfg.creatorId = Number(creatorId) || 0;
  cfg.universeId = Number(universeId) || 0;
  cfg.testPlaceId = Number(testPlaceId) || 0;
  fs.writeFileSync(cloudPath, JSON.stringify(cfg, null, 2) + "\n", "utf8");
}
NODE

if [[ "$SKIP_GIT_INIT" -eq 0 ]]; then
  if [[ ! -d "$RESOLVED_TARGET/.git" ]]; then
    git -C "$RESOLVED_TARGET" init -q
  fi
  mkdir -p "$RESOLVED_TARGET/.git/hooks"
  cat > "$RESOLVED_TARGET/.git/hooks/pre-commit" <<'HOOK'
#!/usr/bin/env bash
set -euo pipefail
./scripts/verify.sh
HOOK
  chmod +x "$RESOLVED_TARGET/.git/hooks/pre-commit"
fi

if [[ "$SKIP_VERIFY" -eq 0 ]]; then
  (
    cd "$RESOLVED_TARGET"
    bash scripts/sync-packages.sh
    bash scripts/verify.sh
  )
fi

echo "PASS: Mobile MVP scaffold ready at $RESOLVED_TARGET"
echo "Next steps:"
echo "  1. Fill universeId, testPlaceId, and creatorId in roblox-cloud.json (non-secret IDs)."
echo "  2. Set ROBLOX_OPEN_CLOUD_API_KEY in Antigravity credentials (or GitHub Actions secrets)."
echo "  3. Preflight check: node scripts/cloud/open-cloud.mjs doctor"
echo "  4. Deploy your first phone playtest build: node scripts/cloud/open-cloud.mjs publish --target test"
