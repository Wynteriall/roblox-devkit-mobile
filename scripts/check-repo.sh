#!/usr/bin/env bash
# Automated repository guardrail for roblox-devkit-mobile (Linux bash).
set -euo pipefail

SKIP_STARTER_KIT_LUAU=0
for arg in "$@"; do
  case "$arg" in
    --skip-starter-kit-luau) SKIP_STARTER_KIT_LUAU=1 ;;
    -h|--help)
      echo "Usage: $0 [--skip-starter-kit-luau]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PATH="$HOME/.rokit/bin:$PATH"

START_MS="$(node -e 'console.log(Date.now())')"
FAILURES=()
CHECK_COUNT=0

add_failure() {
  FAILURES+=("$1")
}

# 1. .gitattributes exists
CHECK_COUNT=$((CHECK_COUNT + 1))
if [[ ! -f "$REPO_ROOT/.gitattributes" ]]; then
  add_failure "[gitattributes] Missing .gitattributes at repo root"
fi

# 2. No stray Windows .ps1 scripts left in mobile repo
CHECK_COUNT=$((CHECK_COUNT + 1))
PS1_FOUND="$(find "$REPO_ROOT" -not -path '*/.git/*' -name '*.ps1' || true)"
if [[ -n "$PS1_FOUND" ]]; then
  add_failure "[no-ps1] Found Windows .ps1 files in mobile repo: $PS1_FOUND"
fi

# 3. Bash syntax check on all *.sh scripts + setup-cloud-env.sh parity check
CHECK_COUNT=$((CHECK_COUNT + 2))
while IFS= read -r sh_file; do
  [[ -z "$sh_file" ]] && continue
  if ! bash -n "$sh_file" 2>/tmp/check-repo-bash.err; then
    rel="${sh_file#"$REPO_ROOT"/}"
    add_failure "[bash-syntax] $rel: $(cat /tmp/check-repo-bash.err)"
  fi
done < <(find "$REPO_ROOT" -not -path '*/.git/*' -not -path '*/Packages/*' -not -path '*/ServerPackages/*' -not -path '*/dist/*' -name '*.sh')

if [[ ! -x "$REPO_ROOT/starter-kit/scripts/setup-cloud-env.sh" ]]; then
  add_failure "[setup-parity] Missing executable starter-kit/scripts/setup-cloud-env.sh"
elif ! cmp -s "$REPO_ROOT/scripts/setup-cloud-env.sh" "$REPO_ROOT/starter-kit/scripts/setup-cloud-env.sh"; then
  add_failure "[setup-parity] starter-kit/scripts/setup-cloud-env.sh drifted from scripts/setup-cloud-env.sh"
fi

# 4. UTF-8 BOM, JSON validity, __DEV_BUILD__ guard, and unpinned raw.githubusercontent checks (Node)
CHECK_COUNT=$((CHECK_COUNT + 4))
if ! node - "$REPO_ROOT" <<'NODE'
const fs = require("node:fs");
const path = require("node:path");

const repoRoot = process.argv[2];
const skipDirs = new Set([".git", "node_modules", "Packages", "ServerPackages", "dist", ".tools"]);
const bomExts = new Set([
  ".md", ".json", ".toml", ".luau", ".lua", ".mjs", ".cjs", ".js",
  ".sh", ".yml", ".yaml", ".blink", ".txt", ".gitignore", ".gitattributes", ".luaurc"
]);

const failures = [];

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

const files = walk(repoRoot);

for (const filePath of files) {
  const rel = path.relative(repoRoot, filePath).replace(/\\/g, "/");
  const ext = path.extname(filePath).toLowerCase();
  const base = path.basename(filePath).toLowerCase();
  const buf = fs.readFileSync(filePath);

  // UTF-8 BOM guard
  if ((bomExts.has(ext) || bomExts.has(base)) && buf.length >= 3 && buf[0] === 0xef && buf[1] === 0xbb && buf[2] === 0xbf) {
    failures.push(`[utf8-bom] UTF-8 BOM found in ${rel}`);
  }

  // JSON parse check
  if (ext === ".json") {
    try {
      JSON.parse(buf.toString("utf8"));
    } catch (err) {
      failures.push(`[json] Invalid JSON in ${rel}: ${err.message}`);
    }
  }

  // Guard against bare `if __DEV_BUILD__ then` or legacy `__STUDIO_DEV__` outside historical research/ADRs
  if ((ext === ".luau" || ext === ".lua" || ext === ".md") && !rel.startsWith("docs/research/") && !rel.startsWith("docs/adr/")) {
    const lines = buf.toString("utf8").split(/\r?\n/);
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i];
      if (/\bif\s+__DEV_BUILD__\s+then\b/.test(line) && !/(?:never\s+(?:use\s+|write\s+)?bare|bans\s+bare)/i.test(line)) {
        failures.push(`[dev-build-guard] ${rel}:${i + 1}: bare 'if __DEV_BUILD__ then' evaluates falsy in dev; use 'if __DEV_BUILD__ ~= false then'`);
      }
      if (/\b__STUDIO_DEV__\b/.test(line) && rel !== "scripts/check-repo.sh") {
        failures.push(`[legacy-guard] ${rel}:${i + 1}: legacy __STUDIO_DEV__ found; migrate to __DEV_BUILD__`);
      }
    }
  }

  // Ban unpinned raw.githubusercontent.com/.../main/ downloads in scripts/
  if (rel.startsWith("scripts/") && rel !== "scripts/check-repo.sh") {
    const lines = buf.toString("utf8").split(/\r?\n/);
    for (let i = 0; i < lines.length; i++) {
      if (/raw\.githubusercontent\.com\/[^/\s]+\/[^/\s]+\/main\//.test(lines[i])) {
        failures.push(`[unpinned-url] ${rel}:${i + 1}: unpinned raw.githubusercontent.com .../main/ URL`);
      }
    }
  }
}

if (failures.length > 0) {
  for (const f of failures) console.error(f);
  process.exit(1);
}
NODE
then
  add_failure "[node-hygiene] Repo hygiene checks failed (see errors above)"
fi

# 8. Node syntax check on all *.mjs scripts
CHECK_COUNT=$((CHECK_COUNT + 1))
while IFS= read -r mjs_file; do
  [[ -z "$mjs_file" ]] && continue
  if ! node --check "$mjs_file" 2>/tmp/check-repo-mjs.err; then
    rel="${mjs_file#"$REPO_ROOT"/}"
    add_failure "[mjs-syntax] $rel: $(cat /tmp/check-repo-mjs.err)"
  fi
done < <(find "$REPO_ROOT" -not -path '*/.git/*' -not -path '*/node_modules/*' -name '*.mjs')

# 9. Plugin validator
CHECK_COUNT=$((CHECK_COUNT + 1))
if ! out="$(node "$REPO_ROOT/scripts/validate-plugin.mjs" 2>&1)"; then
  add_failure "[validate-plugin] $out"
fi

# 10. Offline starter-kit Luau checks
if [[ "$SKIP_STARTER_KIT_LUAU" -eq 0 ]] && [[ -d "$REPO_ROOT/starter-kit" ]]; then
  run_starter_check() {
    local label="$1"
    shift
    CHECK_COUNT=$((CHECK_COUNT + 1))
    local exe="$1"
    if ! command -v "$exe" >/dev/null 2>&1; then
      add_failure "[$label] Missing CLI '$exe' on PATH (run ./scripts/setup-cloud-env.sh or pass --skip-starter-kit-luau)"
      return
    fi
    if ! out="$(cd "$REPO_ROOT/starter-kit" && "$@" 2>&1)"; then
      add_failure "[$label] $out"
    fi
  }

  run_starter_check "starter-kit-stylua" stylua --check src tests scripts/world scripts/perf
  run_starter_check "starter-kit-lune-tests" lune run tests/unit/run.luau
  run_starter_check "starter-kit-hotloops" lune run scripts/perf/audit_hotloops.luau
fi

END_MS="$(node -e 'console.log(Date.now())')"
ELAPSED_MS=$((END_MS - START_MS))

if [[ "${#FAILURES[@]}" -gt 0 ]]; then
  echo "FAIL: ${#FAILURES[@]} repo guardrail failure(s) across $CHECK_COUNT checks (${ELAPSED_MS} ms):" >&2
  for f in "${FAILURES[@]}"; do
    echo "  - $f" >&2
  done
  exit 1
fi

echo "PASS: $CHECK_COUNT repo checks green (${ELAPSED_MS} ms)."
