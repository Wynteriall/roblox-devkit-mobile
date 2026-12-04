#!/usr/bin/env bash
# Idempotent Linux cloud VM toolchain bootstrap for roblox-devkit-mobile.
# Installs all 10 pinned Roblox CLI tools from direct GitHub Release URLs (avoids api.github.com rate limits)
# into ~/.rokit/bin, plus optional --with-blender for headless 3D .glb generation.
set -euo pipefail

WITH_BLENDER=0
SKIP_GITHOOKS=0

for arg in "$@"; do
  case "$arg" in
    --with-blender) WITH_BLENDER=1 ;;
    --skip-githooks) SKIP_GITHOOKS=1 ;;
    -h|--help)
      echo "Usage: $0 [--with-blender] [--skip-githooks]"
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
BIN_DIR="$HOME/.rokit/bin"

mkdir -p "$BIN_DIR"
export PATH="$BIN_DIR:$PATH"

ARCH="$(uname -m)"
case "$ARCH" in
  x86_64|amd64)
    A_RUST="x86_64"
    A_GO="x86_64"
    A_LUAU="x86_64"
    ;;
  aarch64|arm64)
    A_RUST="aarch64"
    A_GO="aarch64"
    A_LUAU="arm64"
    ;;
  *)
    echo "FAIL: Unsupported Linux architecture: $ARCH" >&2
    exit 1
    ;;
esac

install_tool() {
  local bin_name="$1"
  local url="$2"

  if [[ -x "$BIN_DIR/$bin_name" ]]; then
    return 0
  fi

  echo "Installing $bin_name..."
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  local archive="$tmp_dir/archive"
  curl -fsSL "$url" -o "$archive"

  mkdir -p "$tmp_dir/out"
  case "$url" in
    *.zip)
      if command -v unzip >/dev/null 2>&1; then
        unzip -qo "$archive" -d "$tmp_dir/out"
      else
        python3 -m zipfile -e "$archive" "$tmp_dir/out"
      fi
      ;;
    *.tar.xz)
      tar -xJf "$archive" -C "$tmp_dir/out"
      ;;
    *.tar.gz|*.tgz)
      tar -xzf "$archive" -C "$tmp_dir/out"
      ;;
    *)
      echo "FAIL: Unsupported archive format for $url" >&2
      rm -rf "$tmp_dir"
      exit 1
      ;;
  esac

  local found
  found="$(find "$tmp_dir/out" -type f -name "$bin_name" | head -n 1)"
  if [[ -z "$found" ]]; then
    echo "FAIL: Binary '$bin_name' not found inside $url" >&2
    rm -rf "$tmp_dir"
    exit 1
  fi

  install -m 0755 "$found" "$BIN_DIR/$bin_name"
  rm -rf "$tmp_dir"
}

# Pinned release URLs matching starter-kit/rokit.toml (direct downloads bypass api.github.com 60/hr limit)
TOOL_SPECS=(
  "rojo|https://github.com/rojo-rbx/rojo/releases/download/v7.7.1/rojo-7.7.1-linux-${A_RUST}.zip"
  "lune|https://github.com/lune-org/lune/releases/download/v0.11.1/lune-0.11.1-linux-${A_RUST}.zip"
  "selene|https://github.com/Kampfkarren/selene/releases/download/0.32.0/selene-0.32.0-linux.zip"
  "stylua|https://github.com/JohnnyMorganz/StyLua/releases/download/v2.6.0/stylua-linux-${A_RUST}.zip"
  "luau-lsp|https://github.com/JohnnyMorganz/luau-lsp/releases/download/1.70.1/luau-lsp-linux-${A_LUAU}.zip"
  "wally|https://github.com/UpliftGames/wally/releases/download/v0.3.2/wally-v0.3.2-linux.zip"
  "wally-package-types|https://github.com/JohnnyMorganz/wally-package-types/releases/download/v1.7.0/wally-package-types-linux-${A_RUST}.zip"
  "blink|https://github.com/1Axen/blink/releases/download/v0.18.9/blink-linux-${A_GO}.tar.xz"
  "darklua|https://github.com/seaofvoices/darklua/releases/download/v0.19.0/darklua-linux-${A_RUST}.zip"
  "asphalt|https://github.com/jackTabsCode/asphalt/releases/download/v2.0.2/asphalt-${A_RUST}-unknown-linux-gnu.tar.xz"
)

INSTALL_PIDS=()
INSTALL_NAMES=()
for spec in "${TOOL_SPECS[@]}"; do
  tool_name="${spec%%|*}"
  tool_url="${spec#*|}"
  if [[ ! -x "$BIN_DIR/$tool_name" ]]; then
    install_tool "$tool_name" "$tool_url" &
    INSTALL_PIDS+=("$!")
    INSTALL_NAMES+=("$tool_name")
  fi
done

INSTALL_FAILED=()
for i in "${!INSTALL_PIDS[@]}"; do
  if ! wait "${INSTALL_PIDS[$i]}"; then
    INSTALL_FAILED+=("${INSTALL_NAMES[$i]}")
  fi
done

if [[ "${#INSTALL_FAILED[@]}" -gt 0 ]]; then
  echo "FAIL: Failed to install tools: ${INSTALL_FAILED[*]}" >&2
  exit 1
fi

if [[ -f "$HOME/.bashrc" ]] && ! grep -q '\.rokit/bin' "$HOME/.bashrc"; then
  printf '\nexport PATH="$HOME/.rokit/bin:$PATH"\n' >> "$HOME/.bashrc"
fi

if [[ "$WITH_BLENDER" -eq 1 ]]; then
  if ! command -v blender >/dev/null 2>&1; then
    echo "Installing headless Blender via apt-get..."
    sudo apt-get update -qq
    sudo apt-get install -y -qq blender
  else
    echo "Blender already installed: $(blender --version | head -n 1)"
  fi
fi

if [[ "$SKIP_GITHOOKS" -eq 0 ]] && [[ -d "$REPO_ROOT/.git" && -d "$REPO_ROOT/.githooks" ]]; then
  git -C "$REPO_ROOT" config core.hooksPath .githooks
fi

REQUIRED_TOOLS=(rojo lune selene stylua luau-lsp wally wally-package-types blink darklua asphalt)
MISSING=()
for tool in "${REQUIRED_TOOLS[@]}"; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    MISSING+=("$tool")
  fi
done

if [[ "${#MISSING[@]}" -gt 0 ]]; then
  echo "FAIL: Missing tools after install: ${MISSING[*]}" >&2
  exit 1
fi

echo "PASS: Cloud toolchain ready (${#REQUIRED_TOOLS[@]} pinned tools in $BIN_DIR)."
