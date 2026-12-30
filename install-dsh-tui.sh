#!/usr/bin/env bash
# Install the latest stable Node.js (Linux x64), pnpm, dsh, and dsh-tui.
#
# Steps:
#   1. Download the latest stable Node.js linux-x64 archive from nodejs.org
#      (or NODE_MIRROR), verify its SHA-256, extract it under $HOME, and add
#      its bin directory to PATH via shell startup files.
#   2. Install pnpm globally with npm.
#   3. Install the latest @deepseek-ai/dsh and @deepseek-harness-tui/dsh-tui.
#
# Optional environment variables:
#   NODE_VERSION=v26.15.1                         Install a specific version instead of latest stable.
#   NODE_MIRROR=https://npmmirror.com/mirrors/node Node.js distribution mirror (default: https://nodejs.org/dist).
set -euo pipefail

info() { printf '[install-dsh-tui] %s\n' "$*"; }
warn() { printf '[install-dsh-tui] WARN: %s\n' "$*" >&2; }
die() { printf '[install-dsh-tui] ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: ./install-dsh-tui.sh [--help]

Installs on Linux x64:
  1. latest stable Node.js (extracted to $HOME/node-v<version>-linux-x64, PATH updated)
  2. latest pnpm via npm
  3. latest @deepseek-ai/dsh and @deepseek-harness-tui/dsh-tui via npm

Environment:
  NODE_VERSION   Specific Node.js version (e.g. v26.15.1); default selects the latest stable release.
  NODE_MIRROR    Node.js distribution mirror (default: https://nodejs.org/dist).
EOF
}

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  usage
  exit 0
fi
if [ $# -gt 0 ]; then
  die "unknown argument: $1 (try --help)"
fi

[ "$(uname -s)" = "Linux" ] || die "this script only supports Linux"
case "$(uname -m)" in
  x86_64|amd64) ;;
  *) die "this script only supports x86_64 (linux-x64); detected: $(uname -m)" ;;
esac
[ -n "${HOME:-}" ] || die "HOME is not set"
command -v tar >/dev/null 2>&1 || die "tar is required"

if command -v curl >/dev/null 2>&1; then
  DOWNLOADER="curl"
elif command -v wget >/dev/null 2>&1; then
  DOWNLOADER="wget"
else
  die "curl or wget is required"
fi

download() {
  local url="$1" out="$2"
  if [ "$DOWNLOADER" = "curl" ]; then
    curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 20 -o "$out" "$url" \
      || die "download failed: $url"
  else
    wget -nv -O "$out" --tries=3 --timeout=30 "$url" \
      || die "download failed: $url"
  fi
}

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/install-dsh-tui.XXXXXX")"
trap 'rm -rf -- "$TMP_DIR"' EXIT

MIRROR="${NODE_MIRROR:-https://nodejs.org/dist}"
MIRROR="${MIRROR%/}"
if [ -n "${NODE_VERSION:-}" ]; then
  VERSION="${NODE_VERSION#v}"
  [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
    || die "NODE_VERSION must look like vX.Y.Z or X.Y.Z: $NODE_VERSION"
  DIST_URL="$MIRROR/v$VERSION"
else
  DIST_URL="$MIRROR/latest"
fi

info "Fetching Node.js release checksums from $DIST_URL/SHASUMS256.txt"
download "$DIST_URL/SHASUMS256.txt" "$TMP_DIR/SHASUMS256.txt"

if command -v xz >/dev/null 2>&1; then
  ARCHIVE_EXT="tar.xz"
  TAR_FLAG="-xJf"
  ARCHIVE_RE='tar\.xz$'
else
  warn "xz not found; falling back to node-*-linux-x64.tar.gz"
  ARCHIVE_EXT="tar.gz"
  TAR_FLAG="-xzf"
  ARCHIVE_RE='tar\.gz$'
fi

LINE="$(grep -E "^[0-9a-fA-F]{64}  node-v[0-9]+\.[0-9]+\.[0-9]+-linux-x64\.${ARCHIVE_RE}" \
  "$TMP_DIR/SHASUMS256.txt" | head -n 1 || true)"
[ -n "$LINE" ] || die "could not find a linux-x64 Node.js archive in SHASUMS256.txt"
read -r NODE_SHA256 NODE_TARBALL <<< "$LINE"
case "$NODE_TARBALL" in
  node-v*-linux-x64."$ARCHIVE_EXT") ;;
  *) die "unexpected Node.js archive name: $NODE_TARBALL" ;;
esac

NODE_VERSION_ACTUAL="$(printf '%s\n' "$NODE_TARBALL" \
  | sed -E 's/^node-(v[0-9]+\.[0-9]+\.[0-9]+)-linux-x64\..*$/\1/')"
[ -n "$NODE_VERSION_ACTUAL" ] || die "failed to parse Node.js version from $NODE_TARBALL"

NODE_DIR="$HOME/node-${NODE_VERSION_ACTUAL}-linux-x64"
NODE_BIN="$NODE_DIR/bin/node"
NPM_BIN="$NODE_DIR/bin/npm"
info "Selected Node.js: $NODE_VERSION_ACTUAL ($NODE_TARBALL)"

if [ -x "$NODE_BIN" ] && [ "$("$NODE_BIN" --version 2>/dev/null || true)" = "$NODE_VERSION_ACTUAL" ]; then
  info "Node.js $NODE_VERSION_ACTUAL already present at $NODE_DIR; skipping download/extract"
else
  info "Downloading $DIST_URL/$NODE_TARBALL"
  download "$DIST_URL/$NODE_TARBALL" "$TMP_DIR/$NODE_TARBALL"
  if command -v sha256sum >/dev/null 2>&1; then
    info "Verifying archive checksum"
    printf '%s  %s\n' "$NODE_SHA256" "$TMP_DIR/$NODE_TARBALL" | sha256sum -c - >/dev/null \
      || die "Node.js archive checksum mismatch"
  else
    warn "sha256sum not found; skipping archive checksum verification"
  fi
  info "Extracting Node.js into $HOME"
  rm -rf -- "$NODE_DIR"
  tar "$TAR_FLAG" "$TMP_DIR/$NODE_TARBALL" -C "$HOME"
  [ -x "$NODE_BIN" ] || die "Node.js binary not found after extraction: $NODE_BIN"
fi

# Persist PATH in shell startup files using a managed, idempotent block.
BLOCK_START="# >>> node (managed by install-dsh-tui.sh) >>>"
BLOCK_END="# <<< node (managed by install-dsh-tui.sh) <<<"
upsert_path_block() {
  local file="$1" tmp
  mkdir -p "$(dirname "$file")"
  touch "$file"
  tmp="$(mktemp "${TMPDIR:-/tmp}/install-dsh-tui-profile.XXXXXX")"
  awk -v start="$BLOCK_START" -v end="$BLOCK_END" '
    $0 == start { inblock = 1; next }
    $0 == end { inblock = 0; next }
    !inblock { print }
  ' "$file" > "$tmp"
  {
    printf '%s\n' "$BLOCK_START"
    printf 'export NODE_HOME="$HOME/%s"\n' "$(basename "$NODE_DIR")"
    printf 'case ":$PATH:" in\n'
    printf '  *":$NODE_HOME/bin:"*) ;;\n'
    printf '  *) export PATH="$NODE_HOME/bin:$PATH" ;;\n'
    printf 'esac\n'
    printf '%s\n' "$BLOCK_END"
  } >> "$tmp"
  cat "$tmp" > "$file"
  rm -f -- "$tmp"
}

PROFILE_FILES=("$HOME/.bashrc" "$HOME/.profile")
for f in "$HOME/.bash_profile" "$HOME/.zshrc" "$HOME/.zprofile"; do
  if [ -f "$f" ] || { [ "$f" = "$HOME/.zshrc" ] && [ "$(basename "${SHELL:-}")" = "zsh" ]; }; then
    PROFILE_FILES+=("$f")
  fi
done
for f in "${PROFILE_FILES[@]}"; do
  upsert_path_block "$f"
done
info "PATH configuration written to: ${PROFILE_FILES[*]}"

export PATH="$NODE_DIR/bin:$PATH"
hash -r 2>/dev/null || true
export NPM_CONFIG_PREFIX="$NODE_DIR"
info "Using node $("$NODE_BIN" --version), npm $("$NPM_BIN" --version)"

info "Installing latest pnpm via npm"
"$NPM_BIN" install -g --no-fund --no-audit --allow-scripts=pnpm pnpm@latest

info "Installing latest dsh and dsh-tui via npm"
# npm 11.21+ blocks dependency install scripts unless explicitly allowed.
# These are the native/helper setup scripts required by current dsh/dsh-tui releases.
"$NPM_BIN" install -g --no-fund --no-audit \
  --allow-scripts=@deepseek-ai/dsh-subprocess-local,koffi,node-pty,protobufjs \
  @deepseek-ai/dsh@latest @deepseek-harness-tui/dsh-tui@latest

PNPM_BIN="$NODE_DIR/bin/pnpm"
DSH_BIN="$NODE_DIR/bin/dsh"
DSH_TUI_BIN="$NODE_DIR/bin/dsh-tui"
for bin in "$PNPM_BIN" "$DSH_BIN" "$DSH_TUI_BIN"; do
  [ -x "$bin" ] || die "expected binary not found after install: $bin"
done

info "Installed versions:"
info "  node:          $("$NODE_BIN" --version) ($NODE_BIN)"
info "  npm:           $("$NPM_BIN" --version)"
info "  pnpm:          $("$PNPM_BIN" --version)"
info "  dsh binary:    $DSH_BIN"
info "  dsh-tui binary:$DSH_TUI_BIN"
info "Global npm packages:"
"$NPM_BIN" ls -g --depth=0 || true

cat <<EOF

[install-dsh-tui] Done.
The current shell's PATH was not changed; open a new terminal or run:
  source "$HOME/.bashrc"

Then verify:
  node --version && pnpm --version && dsh --version && dsh-tui version
EOF
