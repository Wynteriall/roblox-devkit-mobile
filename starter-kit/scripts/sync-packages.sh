#!/usr/bin/env bash
# Syncs Roblox global types, Selene stdlib, Wally packages, Rojo sourcemap, and Luau package types.
set -euo pipefail

REFRESH_TYPES=0
for arg in "$@"; do
  case "$arg" in
    --refresh-types) REFRESH_TYPES=1 ;;
    -h|--help)
      echo "Usage: $0 [--refresh-types]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TOOLS_DIR="$PROJECT_ROOT/.tools"
GLOBAL_TYPES_PATH="$TOOLS_DIR/globalTypes.d.luau"
GLOBAL_TYPES_URL="https://luau-lsp.pages.dev/type-definitions/globalTypes.None.d.luau"
ROBLOX_STD_PATH="$PROJECT_ROOT/roblox.yml"

export PATH="$HOME/.rokit/bin:$PATH"

MISSING_CLIS=()
for cli in selene wally rojo wally-package-types lune stylua luau-lsp blink darklua; do
  if ! command -v "$cli" >/dev/null 2>&1; then
    MISSING_CLIS+=("$cli")
  fi
done

if [[ "${#MISSING_CLIS[@]}" -gt 0 ]]; then
  if [[ -f "$SCRIPT_DIR/setup-cloud-env.sh" ]]; then
    echo "Missing CLIs (${MISSING_CLIS[*]}) — bootstrapping via scripts/setup-cloud-env.sh..."
    bash "$SCRIPT_DIR/setup-cloud-env.sh" --skip-githooks
  else
    echo "FAIL [prereq]: Required CLIs (${MISSING_CLIS[*]}) not found on PATH. Run scripts/setup-cloud-env.sh." >&2
    exit 1
  fi
fi

cd "$PROJECT_ROOT"
mkdir -p "$TOOLS_DIR"

if [[ -f "$PROJECT_ROOT/scripts/world/build_world.luau" ]]; then
  lune run scripts/world/build_world.luau
fi

if [[ "$REFRESH_TYPES" -eq 1 || ! -f "$GLOBAL_TYPES_PATH" ]]; then
  curl -fsSL "$GLOBAL_TYPES_URL" -o "$GLOBAL_TYPES_PATH.tmp"
  mv "$GLOBAL_TYPES_PATH.tmp" "$GLOBAL_TYPES_PATH"
fi

if [[ "$REFRESH_TYPES" -eq 1 || ! -f "$ROBLOX_STD_PATH" ]]; then
  selene generate-roblox-std
fi

wally install
rojo sourcemap default.project.json --output sourcemap.json --include-non-scripts

if [[ -d "$PROJECT_ROOT/Packages" ]]; then
  wally-package-types --sourcemap sourcemap.json Packages
fi

if [[ -d "$PROJECT_ROOT/ServerPackages" ]]; then
  wally-package-types --sourcemap sourcemap.json ServerPackages
fi

rojo sourcemap default.project.json --output sourcemap.json --include-non-scripts

echo "PASS: sync-packages complete."
