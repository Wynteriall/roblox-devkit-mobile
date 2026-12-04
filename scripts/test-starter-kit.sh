#!/usr/bin/env bash
# End-to-end verification for starter-kit/ and scripts/new-mvp.sh on Linux.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export PATH="$HOME/.rokit/bin:$PATH"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

echo "Running end-to-end starter-kit test in $TMP_ROOT..."

bash "$REPO_ROOT/scripts/new-mvp.sh" \
  --name smoke-mvp \
  --parent-dir "$TMP_ROOT" \
  --creator-id 12345 \
  --universe-id 100 \
  --test-place-id 200 \
  --wally-scope testscope

MVP_DIR="$TMP_ROOT/smoke-mvp"

(
  cd "$MVP_DIR"
  if [[ ! -x "scripts/setup-cloud-env.sh" ]]; then
    echo "FAIL: Missing executable scripts/setup-cloud-env.sh in scaffolded MVP" >&2
    exit 1
  fi
  bash scripts/setup-cloud-env.sh --skip-githooks >/dev/null
  bash scripts/build-dev.sh
  bash scripts/build-release.sh
  lune run scripts/perf/audit_rbxl.luau dist/dev.rbxl dist/release.rbxl
  node scripts/cloud/open-cloud.mjs --help >/dev/null
  node scripts/cloud/open-cloud.mjs doctor --dry-run
)

# Verify dev.rbxl kept dev markers while release.rbxl stripped them (already checked in build-release.sh)
if [[ ! -f "$MVP_DIR/dist/dev.rbxl" || ! -f "$MVP_DIR/dist/release.rbxl" ]]; then
  echo "FAIL: Missing dist/dev.rbxl or dist/release.rbxl" >&2
  exit 1
fi

echo "PASS: starter-kit end-to-end test green (new-mvp, bootstrap, sync, verify, doctor, build-dev, build-release, audit_rbxl)."
