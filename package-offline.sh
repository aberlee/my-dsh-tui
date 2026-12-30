#!/usr/bin/env bash
# Package the current machine's Node.js, dsh, and dsh-tui into offline bundles.
#
# Produces two archives under dist/my-dsh-tui-offline/ by default:
#   1. tools bundle: Node runtime + npm + global dsh + minimal global dsh-tui launcher
#      + minimal @opencode/cli (when installed)
#   2. profile bundle: ~/.dsh/profiles/dsh-tui scaffolding + node_modules (no user config/logs)
#
# Both bundles include an installer script and README; bundled OC theme JSONs
# (when available) ride along in the profile bundle. User data, credentials,
# sessions, preferences, custom themes, and local configuration are never included.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${DSH_OFFLINE_OUT_DIR:-$SCRIPT_DIR/dist/my-dsh-tui-offline}"
TOOLS_ONLY=0
PROFILE_ONLY=0

info() { printf '[package-offline] %s\n' "$*"; }
warn() { printf '[package-offline] WARN: %s\n' "$*" >&2; }
die() { printf '[package-offline] ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: ./package-offline.sh [--out <dir>] [--tools-only] [--profile-only]

Packages the current machine's Node.js, dsh, dsh-tui, and opencode (when installed) into two offline archives:
  dsh-tui-offline-tools-node-<ver>-dsh-<ver>-dsh-tui-<ver>[-opencode-<ver>]-linux-x64.tar.gz
  dsh-tui-offline-profile-<dsh-tui-ver>-linux-x64.tar.gz

Options:
  --out <dir>      Output directory (default: ./dist/my-dsh-tui-offline)
  --tools-only     Build only the tools bundle
  --profile-only   Build only the profile bundle
  --help           Show this help

Environment overrides:
  DSH_HOME         DSH home directory (default: ~/.dsh)
  DSH_PROFILE_DIR  Profile directory (default: $DSH_HOME/profiles/dsh-tui)
  NODE_BIN         Node executable to package (default: node from PATH)
  DSH_PKG_DIR      Global @deepseek-ai/dsh package directory
  DSH_TUI_PKG_DIR  Global @deepseek-harness-tui/dsh-tui package directory
  OPENCODE_PKG_DIR Global @opencode/cli package directory
  DSH_TUI_THEMES_DIR  OC theme JSON source directory (default: matching
                    dist/ OC patch themes, fallback ~/.dsh-tui/themes)
  DSH_OFFLINE_OUT_DIR  Output directory
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --out)
      [ $# -ge 2 ] || { echo "ERROR: --out needs a directory" >&2; exit 2; }
      OUT_DIR="$2"; shift 2 ;;
    --tools-only)
      TOOLS_ONLY=1; shift ;;
    --profile-only)
      PROFILE_ONLY=1; shift ;;
    --help|-h)
      usage; exit 0 ;;
    *)
      echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done
[ "$TOOLS_ONLY" -eq 0 ] || [ "$PROFILE_ONLY" -eq 0 ] || die "--tools-only and --profile-only cannot be used together"

[ "$(uname -s)" = "Linux" ] || die "this script only supports Linux"
case "$(uname -m)" in
  x86_64|amd64) ;;
  *) die "this script only supports x86_64 (linux-x64); detected: $(uname -m)" ;;
esac
command -v tar >/dev/null 2>&1 || die "tar is required"
command -v sha256sum >/dev/null 2>&1 || die "sha256sum is required"

NODE_BIN="${NODE_BIN:-$(command -v node || true)}"
[ -n "$NODE_BIN" ] && [ -x "$NODE_BIN" ] || die "node not found in PATH (or set NODE_BIN)"
NODE_REAL="$(readlink -f "$NODE_BIN")"
[ "$(basename "$NODE_REAL")" = "node" ] || die "unexpected node executable path: $NODE_REAL"
NODE_DIR="$(dirname "$(dirname "$NODE_REAL")")"
NODE_DIR_NAME="$(basename "$NODE_DIR")"
NODE_VERSION="$("$NODE_BIN" --version)"
NODE_PLATFORM="$("$NODE_BIN" -p 'process.platform + "-" + process.arch')"
[ "$NODE_PLATFORM" = "linux-x64" ] || die "node must be linux-x64; detected: $NODE_PLATFORM"
[ -d "$NODE_DIR/lib/node_modules" ] || die "node global node_modules not found under $NODE_DIR/lib/node_modules"
pkg_version() {
  "$NODE_BIN" -e 'console.log(require(process.argv[1]).version || "")' "$1/package.json"
}
pkg_name() {
  "$NODE_BIN" -e 'console.log(require(process.argv[1]).name || "")' "$1/package.json"
}

if [ "$PROFILE_ONLY" -eq 0 ]; then
  NPM_PKG_DIR="$NODE_DIR/lib/node_modules/npm"
  DSH_PKG_DIR="${DSH_PKG_DIR:-$NODE_DIR/lib/node_modules/@deepseek-ai/dsh}"
  DSH_TUI_PKG_DIR="${DSH_TUI_PKG_DIR:-$NODE_DIR/lib/node_modules/@deepseek-harness-tui/dsh-tui}"
  [ -f "$DSH_PKG_DIR/package.json" ] || die "global dsh package not found: $DSH_PKG_DIR"
  [ "$(pkg_name "$DSH_PKG_DIR")" = "@deepseek-ai/dsh" ] || die "not @deepseek-ai/dsh: $DSH_PKG_DIR"
  [ -f "$DSH_TUI_PKG_DIR/package.json" ] || die "global dsh-tui package not found: $DSH_TUI_PKG_DIR"
  [ "$(pkg_name "$DSH_TUI_PKG_DIR")" = "@deepseek-harness-tui/dsh-tui" ] || die "not @deepseek-harness-tui/dsh-tui: $DSH_TUI_PKG_DIR"
  DSH_VERSION="$(pkg_version "$DSH_PKG_DIR")"
  DSH_TUI_VERSION="$(pkg_version "$DSH_TUI_PKG_DIR")"
  if [ -d "$NPM_PKG_DIR" ]; then NPM_VERSION="$(pkg_version "$NPM_PKG_DIR")"; else NPM_VERSION=""; fi
  OPENCODE_PKG_DIR="${OPENCODE_PKG_DIR:-$NODE_DIR/lib/node_modules/@opencode/cli}"
  INCLUDE_OPENCODE=0
  OPENCODE_VERSION=""
  if [ -f "$OPENCODE_PKG_DIR/package.json" ] && [ -x "$OPENCODE_PKG_DIR/bin/opencode.exe" ] \
    && [ "$(pkg_name "$OPENCODE_PKG_DIR")" = "@opencode/cli" ]; then
    OPENCODE_VERSION="$(pkg_version "$OPENCODE_PKG_DIR")"
    INCLUDE_OPENCODE=1
  else
    warn "opencode not found at $OPENCODE_PKG_DIR; tools bundle will not include opencode"
  fi
fi

if [ "$TOOLS_ONLY" -eq 0 ]; then
  DSH_HOME_DIR="${DSH_HOME:-$HOME/.dsh}"
  PROFILE_DIR="${DSH_PROFILE_DIR:-$DSH_HOME_DIR/profiles/dsh-tui}"
  PROFILE_TUI_DIR="$PROFILE_DIR/node_modules/@deepseek-harness-tui/dsh-tui"
  [ -f "$PROFILE_DIR/package.json" ] || die "dsh-tui profile not found: $PROFILE_DIR"
  [ -f "$PROFILE_TUI_DIR/package.json" ] || die "profile dsh-tui package not found: $PROFILE_TUI_DIR"
  [ "$(pkg_name "$PROFILE_TUI_DIR")" = "@deepseek-harness-tui/dsh-tui" ] || die "unexpected profile dsh-tui package: $PROFILE_TUI_DIR"
  PROFILE_TUI_VERSION="$(pkg_version "$PROFILE_TUI_DIR")"
  [ -d "$PROFILE_DIR/node_modules" ] || die "profile node_modules missing: $PROFILE_DIR/node_modules"

  OC_THEME_FILES=()
  OC_THEME_SOURCE_DIR=""
  if [ -n "${DSH_TUI_THEMES_DIR:-}" ]; then
    [ -d "$DSH_TUI_THEMES_DIR" ] || die "theme source directory not found: $DSH_TUI_THEMES_DIR"
    shopt -s nullglob
    OC_THEME_FILES=("$DSH_TUI_THEMES_DIR"/oc-*.json)
    shopt -u nullglob
    [ "${#OC_THEME_FILES[@]}" -gt 0 ] || die "no oc-*.json theme files found in $DSH_TUI_THEMES_DIR"
    OC_THEME_SOURCE_DIR="$DSH_TUI_THEMES_DIR"
  else
    files=()
    for d in \
      "$SCRIPT_DIR/dist/my-dsh-tui-oc-theme/dsh-tui-${PROFILE_TUI_VERSION}-oc-theme-patch/themes" \
      "$HOME/.dsh-tui/themes"; do
      [ -d "$d" ] || continue
      shopt -s nullglob
      files=("$d"/oc-*.json)
      shopt -u nullglob
      if [ "${#files[@]}" -gt 0 ]; then
        OC_THEME_SOURCE_DIR="$d"
        OC_THEME_FILES=("${files[@]}")
        break
      fi
    done
  fi
  if [ -n "$OC_THEME_SOURCE_DIR" ]; then
    info "OC themes source: $OC_THEME_SOURCE_DIR (${#OC_THEME_FILES[@]} file(s))"
  else
    warn "no oc-*.json OC theme files found; profile bundle will not include OC themes"
  fi
fi

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
# Keep the output directory unambiguous for install-offline.sh: remove older
# generated bundles of the kinds being rebuilt (use separate --out dirs to keep them).
if [ "$PROFILE_ONLY" -eq 0 ]; then
  rm -f -- "$OUT_DIR"/dsh-tui-offline-tools-*.tar.gz "$OUT_DIR"/dsh-tui-offline-tools-*.tar.gz.sha256
fi
if [ "$TOOLS_ONLY" -eq 0 ]; then
  rm -f -- "$OUT_DIR"/dsh-tui-offline-profile-*.tar.gz "$OUT_DIR"/dsh-tui-offline-profile-*.tar.gz.sha256
fi
STAGE_DIR="$(mktemp -d "$OUT_DIR/.staging.XXXXXX")"
trap 'rm -rf -- "$STAGE_DIR"' EXIT
BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

copy_item() {
  local src="$1" dst="$2"
  [ -e "$src" ] || [ -L "$src" ] || die "source missing: $src"
  mkdir -p "$(dirname "$dst")"
  if [ -L "$src" ] || [ ! -d "$src" ]; then
    cp -a -- "$src" "$dst"
  else
    if ! cp -al -- "$src" "$dst" 2>/dev/null; then
      cp -a -- "$src" "$dst"
    fi
  fi
}

assert_in_stage() {
  case "$1" in
    "$STAGE_DIR"/*) ;;
    *) die "refusing to modify path outside staging directory: $1" ;;
  esac
}

write_tools_installer() {
  local file="$1"
  cat > "$file" <<'INSTALL_TOOLS_EOF'
#!/usr/bin/env bash
# Offline installer for the Node.js + dsh + dsh-tui tools bundle.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_ROOT="${DSH_TOOLS_INSTALL_ROOT:-$HOME}"
ALLOW_RUNNING=0
info() { printf '[install-offline-tools] %s\n' "$*"; }
die() { printf '[install-offline-tools] ERROR: %s\n' "$*" >&2; exit 1; }

find_target_users() {
  local target="$1" real pid proc exe cwd cmdline fd link path arg matched skip walk ppid line
  skip=" "
  walk="${BASHPID:-$$}"
  while [ -n "$walk" ] && [ "$walk" -gt 1 ] 2>/dev/null; do
    case "$skip" in *" $walk "*) break ;; esac
    skip="$skip$walk "
    ppid=""
    if [ -r "/proc/$walk/status" ]; then
      while IFS= read -r line; do
        case "$line" in
          PPid:*)
            ppid="${line#PPid:}"
            ppid="${ppid//[[:space:]]/}"
            break ;;
        esac
      done < "/proc/$walk/status"
    fi
    [ -n "$ppid" ] || break
    walk="$ppid"
  done
  real="$(readlink -f "$target" 2>/dev/null || printf '%s' "$target")"
  [ -d "$real" ] || return 0
  for proc in /proc/[0-9]*; do
    [ -d "$proc" ] || continue
    pid="${proc##*/}"
    case "$skip" in *" $pid "*) continue ;; esac
    matched=0
    exe="$(readlink "$proc/exe" 2>/dev/null || true)"
    cwd="$(readlink "$proc/cwd" 2>/dev/null || true)"
    for path in "$real" "$target"; do
      [ -n "$path" ] || continue
      case "$exe" in "$path"|"$path"/*) matched=1; break ;; esac
      case "$cwd" in "$path"|"$path"/*) matched=1; break ;; esac
    done
    if [ "$matched" -eq 0 ] && [ -r "$proc/cmdline" ]; then
      arg=""
      while IFS= read -r -d '' arg || [ -n "$arg" ]; do
        for path in "$real" "$target"; do
          [ -n "$path" ] || continue
          case "$arg" in "$path"|"$path"/*|*"$path/"*) matched=1; break ;; esac
        done
        [ "$matched" -eq 1 ] && break
      done < "$proc/cmdline"
    fi
    if [ "$matched" -eq 0 ] && [ -d "$proc/fd" ]; then
      for fd in "$proc"/fd/*; do
        [ -L "$fd" ] || continue
        link="$(readlink "$fd" 2>/dev/null || true)"
        for path in "$real" "$target"; do
          [ -n "$path" ] || continue
          case "$link" in "$path"|"$path"/*) matched=1; break ;; esac
        done
        [ "$matched" -eq 1 ] && break
      done
    fi
    if [ "$matched" -eq 1 ]; then
      cmdline=""
      [ -r "$proc/cmdline" ] && cmdline="$(tr '\0' ' ' < "$proc/cmdline" 2>/dev/null || true)"
      [ -n "$cmdline" ] || cmdline="$(cat "$proc/comm" 2>/dev/null || true)"
      printf '%s\t%s\n' "$pid" "${cmdline:-unknown}"
    fi
  done
  return 0
}

check_target_not_in_use() {
  local label="$1" target="$2" hint="$3" users pid cmd
  [ -e "$target" ] || return 0
  users="$(find_target_users "$target")"
  [ -n "$users" ] || return 0
  printf '[install-offline-tools] ERROR: %s is in use by running process(es):\n' "$label" >&2
  while IFS=$'\t' read -r pid cmd; do
    [ -n "$pid" ] || continue
    printf '  PID %s: %s\n' "$pid" "$cmd" >&2
  done <<< "$users"
  printf '%s\n' "$hint" >&2
  cat >&2 <<'EOF'
Stop the processes above and re-run the installer, or pass --allow-running to
proceed anyway (not recommended: they keep using the old files under the backup
directory and may fail later; on some filesystems renaming a busy directory fails too).
EOF
  exit 1
}

usage() {
  cat <<'EOF'
Usage: ./install-offline-tools.sh [--root <directory>] [--allow-running]

Copies the bundled Node.js runtime (with npm, dsh, and the dsh-tui launcher)
into <directory> (default: $HOME) and adds its bin directory to PATH in shell
startup files. It does not touch ~/.dsh, sessions, credentials, or profiles.

Before replacing an existing runtime, the installer checks whether any running
process (for example the opencode background service, dsh, or dsh-tui) is using
it and aborts early. Stop those processes first, or pass --allow-running.

Options:
  --root <directory>   Installation root (default: $HOME)
  --allow-running      Upgrade even if the existing runtime is in use

Environment:
  DSH_TOOLS_INSTALL_ROOT   Install root directory (overrides --root default)
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --root)
      [ $# -ge 2 ] || { echo "ERROR: --root needs a directory" >&2; exit 2; }
      INSTALL_ROOT="$2"; shift 2 ;;
    --allow-running)
      ALLOW_RUNNING=1; shift ;;
    --help|-h)
      usage; exit 0 ;;
    *)
      echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[ -n "${HOME:-}" ] || die "HOME is not set"
[ -n "$INSTALL_ROOT" ] || die "install root is empty"
mkdir -p "$INSTALL_ROOT"

SRC_NODE_DIR=""
for d in "$SCRIPT_DIR"/node-v*-linux-x64; do
  if [ -d "$d" ]; then
    SRC_NODE_DIR="$d"
    break
  fi
done
[ -n "$SRC_NODE_DIR" ] || die "bundled node-v*-linux-x64 directory not found in $SCRIPT_DIR"
NODE_NAME="$(basename "$SRC_NODE_DIR")"
TARGET_NODE_DIR="$INSTALL_ROOT/$NODE_NAME"

if [ "$ALLOW_RUNNING" -eq 0 ]; then
  check_target_not_in_use "Existing runtime $TARGET_NODE_DIR" "$TARGET_NODE_DIR" \
    "Suggested steps:
  - opencode background service: \"$TARGET_NODE_DIR/bin/opencode\" service stop
  - dsh / dsh-tui sessions: exit them first"
fi

BACKUP=""
if [ -e "$TARGET_NODE_DIR" ]; then
  BACKUP="${TARGET_NODE_DIR}.bak.$(date +%Y%m%d-%H%M%S)"
  info "Existing runtime found; moving $TARGET_NODE_DIR -> $BACKUP"
  if ! mv "$TARGET_NODE_DIR" "$BACKUP"; then
    die "failed to move existing runtime $TARGET_NODE_DIR (directory busy or permission denied)"
  fi
fi

info "Copying Node runtime to $TARGET_NODE_DIR (this may take a while)..."
if ! cp -a "$SRC_NODE_DIR" "$TARGET_NODE_DIR"; then
  if [ -n "$BACKUP" ] && [ -d "$BACKUP" ]; then
    rm -rf -- "$TARGET_NODE_DIR"
    mv "$BACKUP" "$TARGET_NODE_DIR"
  fi
  die "failed to copy Node runtime"
fi

BLOCK_START="# >>> node (managed by install-offline-tools.sh) >>>"
BLOCK_END="# <<< node (managed by install-offline-tools.sh) <<<"
if [ "$(readlink -f "$INSTALL_ROOT")" = "$(readlink -f "$HOME")" ]; then
  BLOCK_NODE_HOME='$HOME/'"$NODE_NAME"
else
  BLOCK_NODE_HOME="$TARGET_NODE_DIR"
fi

upsert_path_block() {
  local file="$1" tmp
  mkdir -p "$(dirname "$file")"
  touch "$file"
  tmp="$(mktemp "${TMPDIR:-/tmp}/install-offline-tools-profile.XXXXXX")"
  awk -v start="$BLOCK_START" -v end="$BLOCK_END" '
    $0 == start { inblock = 1; next }
    $0 == end { inblock = 0; next }
    !inblock { print }
  ' "$file" > "$tmp"
  {
    printf '%s\n' "$BLOCK_START"
    printf 'export NODE_HOME="%s"\n' "$BLOCK_NODE_HOME"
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

[ -x "$TARGET_NODE_DIR/bin/node" ] || die "node missing after copy: $TARGET_NODE_DIR/bin/node"
[ -x "$TARGET_NODE_DIR/bin/dsh" ] || die "dsh missing after copy: $TARGET_NODE_DIR/bin/dsh"
[ -x "$TARGET_NODE_DIR/bin/dsh-tui" ] || die "dsh-tui launcher missing after copy: $TARGET_NODE_DIR/bin/dsh-tui"

info "PATH configuration written to: ${PROFILE_FILES[*]}"
info "Runtime installed at: $TARGET_NODE_DIR"
"$TARGET_NODE_DIR/bin/node" --version
"$TARGET_NODE_DIR/bin/dsh" --version || true

cat <<EOF

[install-offline-tools] Done.
Next steps:
  1. Install the matching offline profile bundle (./install-offline-profile.sh).
  2. Open a new terminal or run: source "$HOME/.bashrc"
  3. Verify: node --version && dsh --version && dsh-tui version

Notes:
  - Old runtime directories with a different node version are left in place.
  - pnpm is intentionally not bundled; offline runtime does not require it.
EOF
INSTALL_TOOLS_EOF
  chmod 755 "$file"
  bash -n "$file"
}

write_profile_installer() {
  local file="$1"
  cat > "$file" <<'INSTALL_PROFILE_EOF'
#!/usr/bin/env bash
# Offline installer/upgrader for the dsh-tui profile bundle.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_PROFILE="$SCRIPT_DIR/profile"
TARGET=""
KEEP_BACKUP=1
ALLOW_RUNNING=0
info() { printf '[install-offline-profile] %s\n' "$*"; }
warn() { printf '[install-offline-profile] WARN: %s\n' "$*" >&2; }
die() { printf '[install-offline-profile] ERROR: %s\n' "$*" >&2; exit 1; }

find_target_users() {
  local target="$1" real pid proc exe cwd cmdline fd link path arg matched skip walk ppid line
  skip=" "
  walk="${BASHPID:-$$}"
  while [ -n "$walk" ] && [ "$walk" -gt 1 ] 2>/dev/null; do
    case "$skip" in *" $walk "*) break ;; esac
    skip="$skip$walk "
    ppid=""
    if [ -r "/proc/$walk/status" ]; then
      while IFS= read -r line; do
        case "$line" in
          PPid:*)
            ppid="${line#PPid:}"
            ppid="${ppid//[[:space:]]/}"
            break ;;
        esac
      done < "/proc/$walk/status"
    fi
    [ -n "$ppid" ] || break
    walk="$ppid"
  done
  real="$(readlink -f "$target" 2>/dev/null || printf '%s' "$target")"
  [ -d "$real" ] || return 0
  for proc in /proc/[0-9]*; do
    [ -d "$proc" ] || continue
    pid="${proc##*/}"
    case "$skip" in *" $pid "*) continue ;; esac
    matched=0
    exe="$(readlink "$proc/exe" 2>/dev/null || true)"
    cwd="$(readlink "$proc/cwd" 2>/dev/null || true)"
    for path in "$real" "$target"; do
      [ -n "$path" ] || continue
      case "$exe" in "$path"|"$path"/*) matched=1; break ;; esac
      case "$cwd" in "$path"|"$path"/*) matched=1; break ;; esac
    done
    if [ "$matched" -eq 0 ] && [ -r "$proc/cmdline" ]; then
      arg=""
      while IFS= read -r -d '' arg || [ -n "$arg" ]; do
        for path in "$real" "$target"; do
          [ -n "$path" ] || continue
          case "$arg" in "$path"|"$path"/*|*"$path/"*) matched=1; break ;; esac
        done
        [ "$matched" -eq 1 ] && break
      done < "$proc/cmdline"
    fi
    if [ "$matched" -eq 0 ] && [ -d "$proc/fd" ]; then
      for fd in "$proc"/fd/*; do
        [ -L "$fd" ] || continue
        link="$(readlink "$fd" 2>/dev/null || true)"
        for path in "$real" "$target"; do
          [ -n "$path" ] || continue
          case "$link" in "$path"|"$path"/*) matched=1; break ;; esac
        done
        [ "$matched" -eq 1 ] && break
      done
    fi
    if [ "$matched" -eq 1 ]; then
      cmdline=""
      [ -r "$proc/cmdline" ] && cmdline="$(tr '\0' ' ' < "$proc/cmdline" 2>/dev/null || true)"
      [ -n "$cmdline" ] || cmdline="$(cat "$proc/comm" 2>/dev/null || true)"
      printf '%s\t%s\n' "$pid" "${cmdline:-unknown}"
    fi
  done
  return 0
}

check_target_not_in_use() {
  local label="$1" target="$2" hint="$3" users pid cmd
  [ -e "$target" ] || return 0
  users="$(find_target_users "$target")"
  [ -n "$users" ] || return 0
  printf '[install-offline-profile] ERROR: %s is in use by running process(es):\n' "$label" >&2
  while IFS=$'\t' read -r pid cmd; do
    [ -n "$pid" ] || continue
    printf '  PID %s: %s\n' "$pid" "$cmd" >&2
  done <<< "$users"
  printf '%s\n' "$hint" >&2
  cat >&2 <<'EOF'
Stop the processes above and re-run the installer, or pass --allow-running to
proceed anyway (not recommended: they keep using the old files under the backup
directory and may fail later; on some filesystems renaming a busy directory fails too).
EOF
  exit 1
}

usage() {
  cat <<'EOF'
Usage: ./install-offline-profile.sh [--target <profile-dir>] [--allow-running]

Installs or upgrades the dsh-tui profile at:
  ${DSH_HOME:-$HOME/.dsh}/profiles/dsh-tui

Options:
  --target <dir>    Custom profile directory (default: $DSH_HOME/profiles/dsh-tui)
  --allow-running   Upgrade even if the existing profile is in use
  --help            Show this help

Existing profile is backed up next to the target (.bak.<timestamp>), and the
existing cordis.patch.yml plus .plugin-manager are preserved. Fresh installs get
a clean default cordis.patch.yml ([]). Sessions, credentials, storages, and
~/.dsh-tui preferences/history are never touched.

Before replacing an existing profile, the installer checks whether any running
process (for example dsh, dsh-tui, or a plugin process) is using it and aborts
early. Stop those processes first, or pass --allow-running.

Bundled OC themes (themes/oc-*.json) are installed to the themes directory
(default: ~/.dsh-tui/themes, override with DSH_TUI_THEMES_DIR). Existing theme
files with different contents are preserved.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --target)
      [ $# -ge 2 ] || { echo "ERROR: --target needs a directory" >&2; exit 2; }
      TARGET="$2"; shift 2 ;;
    --allow-running)
      ALLOW_RUNNING=1; shift ;;
    --help|-h)
      usage; exit 0 ;;
    *)
      echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[ -d "$SRC_PROFILE" ] || die "bundled profile directory not found: $SRC_PROFILE"
if [ -z "$TARGET" ]; then
  [ -n "${HOME:-}" ] || die "HOME is not set"
  TARGET="${DSH_HOME:-$HOME/.dsh}/profiles/dsh-tui"
fi
mkdir -p "$(dirname "$TARGET")"

if [ "$ALLOW_RUNNING" -eq 0 ]; then
  check_target_not_in_use "Existing profile $TARGET" "$TARGET" \
    "Close all dsh / dsh-tui sessions using this profile (for example exit TUI with /quit), then re-run this installer."
fi

BACKUP=""
ROLLBACK=0
restore_on_error() {
  local status=$?
  if [ "$status" -ne 0 ] && [ "$ROLLBACK" -eq 1 ]; then
    rm -rf -- "$TARGET"
    if [ -n "$BACKUP" ] && [ -d "$BACKUP" ]; then
      mv "$BACKUP" "$TARGET"
      printf '[install-offline-profile] ERROR: install failed; restored previous profile from %s\n' "$BACKUP" >&2
    else
      printf '[install-offline-profile] ERROR: install failed; removed partial profile %s\n' "$TARGET" >&2
    fi
  fi
  exit "$status"
}
trap restore_on_error EXIT

if [ -e "$TARGET" ]; then
  BACKUP="${TARGET}.bak.$(date +%Y%m%d-%H%M%S)"
  if ! mv "$TARGET" "$BACKUP"; then
    die "failed to move existing profile $TARGET (directory busy or permission denied)"
  fi
  info "Existing profile backed up to $BACKUP"
fi
ROLLBACK=1

cp -a "$SRC_PROFILE" "$TARGET"
if [ -n "$BACKUP" ]; then
  if [ -f "$BACKUP/cordis.patch.yml" ]; then
    cp -p -- "$BACKUP/cordis.patch.yml" "$TARGET/cordis.patch.yml"
    info "Preserved existing user config: $TARGET/cordis.patch.yml"
  fi
  if [ -d "$BACKUP/.plugin-manager" ]; then
    cp -a -- "$BACKUP/.plugin-manager" "$TARGET/.plugin-manager"
  fi
fi
[ -f "$TARGET/package.json" ] || die "installed profile is missing package.json"
[ -d "$TARGET/node_modules/@deepseek-harness-tui/dsh-tui" ] || die "installed profile is missing dsh-tui node_modules"

if [ -d "$SCRIPT_DIR/themes" ]; then
  if [ -z "${DSH_TUI_THEMES_DIR:-}" ] && [ -z "${HOME:-}" ]; then
    warn "HOME is not set; skipping bundled OC themes"
  else
    THEMES_DIR="${DSH_TUI_THEMES_DIR:-$HOME/.dsh-tui/themes}"
    theme_count=0
    for theme_src in "$SCRIPT_DIR"/themes/*.json; do
      [ -f "$theme_src" ] || continue
      theme_count=$((theme_count + 1))
      theme_name="$(basename "$theme_src")"
      theme_dst="$THEMES_DIR/$theme_name"
      if [ -f "$theme_dst" ]; then
        if cmp -s "$theme_src" "$theme_dst"; then
          info "Theme already up to date: $theme_dst"
        else
          warn "Keeping existing theme that differs from bundled copy: $theme_dst"
        fi
        continue
      fi
      mkdir -p "$THEMES_DIR"
      cp -p -- "$theme_src" "$theme_dst"
      chmod 644 "$theme_dst"
      info "Installed theme: $theme_dst"
    done
    [ "$theme_count" -gt 0 ] || info "No bundled OC theme files found; skipping theme install."
  fi
fi
ROLLBACK=0

info "Profile installed at: $TARGET"
if [ -n "$BACKUP" ]; then
  ROLLBACK_LINE="  rm -rf \"$TARGET\" && mv \"$BACKUP\" \"$TARGET\""
else
  ROLLBACK_LINE="  (fresh install; no previous profile backup)"
fi
cat <<EOF

[install-offline-profile] Done.
Next steps:
  1. Ensure the tools bundle is installed.
  2. Open a new terminal or run: source "$HOME/.bashrc"
 3. Verify: dsh --version && dsh-tui version && dsh-tui doctor

Rollback (if needed):
$ROLLBACK_LINE
Notes:
  - User config cordis.patch.yml and .plugin-manager were preserved on upgrade.
  - Sessions, credentials, storages, and ~/.dsh-tui preferences are untouched.
  - Missing bundled OC themes are installed to ~/.dsh-tui/themes (or
    DSH_TUI_THEMES_DIR); existing theme files are preserved.
EOF
INSTALL_PROFILE_EOF
  chmod 755 "$file"
  bash -n "$file"
}

write_tools_readme() {
  local file="$1"
  sed \
    -e "s|@NODE_VERSION@|$NODE_VERSION|g" \
    -e "s|@NODE_DIR_NAME@|$NODE_DIR_NAME|g" \
    -e "s|@NPM_VERSION@|$NPM_VERSION|g" \
    -e "s|@DSH_VERSION@|$DSH_VERSION|g" \
    -e "s|@DSH_TUI_VERSION@|$DSH_TUI_VERSION|g" \
    -e "s|@OPENCODE_VERSION@|${OPENCODE_VERSION:-未包含（本机未检测到）}|g" \
    -e "s|@BUILD_DATE@|$BUILD_DATE|g" \
    -e "s|@TOOLS_BASENAME@|$TOOLS_BASENAME|g" \
    > "$file" <<'EOF'
# dsh-tui 离线工具包（Linux x64）

- Node.js：`@NODE_VERSION@`（解压目录 `@NODE_DIR_NAME@`）
- npm：`@NPM_VERSION@`
- dsh：`@DSH_VERSION@`
- dsh-tui：`@DSH_TUI_VERSION@`（全局启动器）
- OpenCode CLI：`@OPENCODE_VERSION@`
- 构建时间：`@BUILD_DATE@`

## 包含内容

- `@NODE_DIR_NAME@/bin/node` 及 `dsh` / `dsh-tui` / `dst` / `npm` / `npx` 命令入口
- `@NODE_DIR_NAME@/lib/node_modules/npm`（Node 自带 npm）
- `@NODE_DIR_NAME@/lib/node_modules/@deepseek-ai/dsh`（运行库与依赖，已排除 `docs/`、`src/`）
- `@NODE_DIR_NAME@/lib/node_modules/@deepseek-harness-tui/dsh-tui` 的全局启动器最小文件（`bin/dsh-tui.js`、`package.json`、`cordis.patch.yml`、`cordis.yml`、`LICENSE`；完整运行时在 profile 包中）
- `@opencode/cli` 的最小运行文件（存在时包含：`bin/opencode.exe`、`package.json`、`opencode` / `opencode2` 入口；不包含 `node_modules/` 中未使用的多平台二进制）
- `install-offline-tools.sh`、`README.md`

## 不包含

- `pnpm`
- Node 的 `include/`、`share/`、文档文件（仅保留 LICENSE）
- 任何用户数据与配置：`~/.dsh`（会话、凭据、storages、profile 配置）、`~/.dsh-tui`（偏好、主题、历史）、`~/.config/opencode`、`~/.local/share/opencode`、`~/.cache/opencode` 等

## 安装 / 升级

```bash
tar -xzf @TOOLS_BASENAME@.tar.gz
cd @TOOLS_BASENAME@
./install-offline-tools.sh
```

脚本会：
1. 把 `@NODE_DIR_NAME@` 复制到 `$HOME`（或 `--root <目录>` 指定目录）；
2. 若目标版本目录已存在，先改名备份为 `*.bak.<时间戳>`；
3. 写入 PATH 管理块到 `~/.bashrc`、`~/.profile` 等 shell 启动文件。

若目标运行时正在被 opencode 后台服务、dsh、dsh-tui 等进程使用，脚本会在修改前检测并中止，避免重命名失败或运行中进程继续使用旧文件；请先停止相关进程再重试（也可用 `--allow-running` 强制继续，但不推荐）。

升级到新版本时旧版本目录（不同 Node 版本）会保留，可确认新版本可用后手动删除。

## 注意

- 运行 dsh-tui 还需要配套的 **profile 包**（`dsh-tui-offline-profile-*.tar.gz`），请一起安装。
- 本包刻意不包含 `pnpm`（离线运行不需要；`dsh-tui doctor` 可能会提示 pnpm 缺失，属正常现象）。
- 安装完成后执行 `source ~/.bashrc` 或重开终端，再验证：

```bash
node --version
dsh --version
dsh-tui version
```
EOF
}

write_profile_readme() {
  local file="$1"
  sed \
    -e "s|@PROFILE_VERSION@|$PROFILE_TUI_VERSION|g" \
    -e "s|@BUILD_DATE@|$BUILD_DATE|g" \
    -e "s|@PROFILE_BASENAME@|$PROFILE_BASENAME|g" \
    > "$file" <<'EOF'
# dsh-tui 离线 Profile 包

- profile 内 dsh-tui 版本：`@PROFILE_VERSION@`（Linux x64）
- 构建时间：`@BUILD_DATE@`

## 包含内容

`profile/` 目录：

- `package.json`、`cordis.yml`、`pnpm-lock.yaml`、`pnpm-workspace.yaml`
- 干净的默认 `cordis.patch.yml`（空的 `[]` 模板）
- `node_modules/` 运行依赖（已排除 pnpm 生成的 `.modules.yaml` 本地元数据）
- `themes/oc-*.json`：配套的 OC 风格主题 JSON（若打包时找到）

## 不包含

- 原机器的用户配置 `cordis.patch.yml`（例如自定义 provider/API 地址）
- 运行日志 `.plugin-manager/`
- `~/.dsh` 下的会话、凭据、storages、配置
- `~/.dsh-tui` 下的偏好、历史、用户自定义/修改过的主题（包内仅附带 OC 主题 JSON，并在目标机缺失时安装）

## 安装 / 升级

先安装离线工具包，再执行：

```bash
tar -xzf @PROFILE_BASENAME@.tar.gz
cd @PROFILE_BASENAME@
./install-offline-profile.sh
```

安装位置默认为 `${DSH_HOME:-$HOME/.dsh}/profiles/dsh-tui`，可用 `--target <目录>` 或环境变量 `DSH_HOME` 指定。

脚本会：
1. 将现有 profile 改名为 `<profile>.bak.<时间戳>` 备份；
2. 复制新 profile；
3. 若为升级且旧 profile 中存在 `cordis.patch.yml`，将其恢复覆盖默认模板；同时保留 `.plugin-manager/`；
4. 将包内 `themes/oc-*.json` 安装到 `${DSH_TUI_THEMES_DIR:-$HOME/.dsh-tui/themes}`；目标机已有同名主题且内容不同时保留现有文件，不覆盖；
5. 失败时自动回滚到备份。

若目标 profile 正在被运行中的 dsh / dsh-tui 使用，脚本会在修改前检测并中止；请先退出相关会话再重试（也可用 `--allow-running` 强制继续，但不推荐）。

全新环境会得到干净的默认 `cordis.patch.yml`（`[]`），之后按需配置 provider/API key；会话、凭据等用户数据完全不受影响。缺失的 OC 主题会安装到 `~/.dsh-tui/themes/`，已有主题不会被覆盖。

## 升级后验证

```bash
source ~/.bashrc
dsh --version
dsh-tui version
dsh-tui doctor
```

`doctor` 中 `pnpm` 显示缺失属于正常现象（离线工具包不包含 pnpm）。

## 回滚

```bash
rm -rf ~/.dsh/profiles/dsh-tui
mv ~/.dsh/profiles/dsh-tui.bak.<时间戳> ~/.dsh/profiles/dsh-tui
```
EOF
}

if [ "$PROFILE_ONLY" -eq 0 ]; then
  TOOLS_BASENAME="dsh-tui-offline-tools-node-${NODE_VERSION}-dsh-${DSH_VERSION}-dsh-tui-${DSH_TUI_VERSION}"
  if [ "$INCLUDE_OPENCODE" -eq 1 ]; then
    TOOLS_BASENAME="${TOOLS_BASENAME}-opencode-${OPENCODE_VERSION}"
  fi
  TOOLS_BASENAME="${TOOLS_BASENAME}-linux-x64"
  TOOLS_ROOT="$STAGE_DIR/$TOOLS_BASENAME"
  NODE_STAGE="$TOOLS_ROOT/$NODE_DIR_NAME"
  info "Staging tools bundle: Node $NODE_VERSION, dsh $DSH_VERSION, dsh-tui $DSH_TUI_VERSION${OPENCODE_VERSION:+, opencode $OPENCODE_VERSION}"

  mkdir -p "$NODE_STAGE/bin" "$NODE_STAGE/lib/node_modules/@deepseek-ai" "$NODE_STAGE/lib/node_modules/@deepseek-harness-tui"
  copy_item "$NODE_DIR/bin/node" "$NODE_STAGE/bin/node"
  [ -f "$NODE_DIR/LICENSE" ] && copy_item "$NODE_DIR/LICENSE" "$NODE_STAGE/LICENSE"

  if [ -d "$NPM_PKG_DIR" ]; then
    copy_item "$NPM_PKG_DIR" "$NODE_STAGE/lib/node_modules/npm"
    for b in npm npx; do
      if [ -e "$NODE_DIR/bin/$b" ] || [ -L "$NODE_DIR/bin/$b" ]; then
        copy_item "$NODE_DIR/bin/$b" "$NODE_STAGE/bin/$b"
      fi
    done
  fi

  copy_item "$DSH_PKG_DIR" "$NODE_STAGE/lib/node_modules/@deepseek-ai/dsh"
  # Docs/src are not needed at runtime.
  rm -rf -- "$NODE_STAGE/lib/node_modules/@deepseek-ai/dsh/docs" "$NODE_STAGE/lib/node_modules/@deepseek-ai/dsh/src"
  for b in dsh; do
    [ -e "$NODE_DIR/bin/$b" ] || [ -L "$NODE_DIR/bin/$b" ] || die "missing bin entry: $NODE_DIR/bin/$b"
    copy_item "$NODE_DIR/bin/$b" "$NODE_STAGE/bin/$b"
  done

  # Global dsh-tui is only a thin launcher once the profile bundle is installed.
  TUI_STAGE="$NODE_STAGE/lib/node_modules/@deepseek-harness-tui/dsh-tui"
  mkdir -p "$TUI_STAGE/bin"
  for rel in package.json bin/dsh-tui.js cordis.patch.yml cordis.yml LICENSE; do
    [ -e "$DSH_TUI_PKG_DIR/$rel" ] || die "missing global dsh-tui file: $DSH_TUI_PKG_DIR/$rel"
    copy_item "$DSH_TUI_PKG_DIR/$rel" "$TUI_STAGE/$rel"
  done
  for b in dsh-tui dst; do
    if [ -e "$NODE_DIR/bin/$b" ] || [ -L "$NODE_DIR/bin/$b" ]; then
      copy_item "$NODE_DIR/bin/$b" "$NODE_STAGE/bin/$b"
    fi
  done

  if [ "$INCLUDE_OPENCODE" -eq 1 ]; then
    OC_STAGE="$NODE_STAGE/lib/node_modules/@opencode/cli"
    mkdir -p "$OC_STAGE/bin"
    copy_item "$OPENCODE_PKG_DIR/package.json" "$OC_STAGE/package.json"
    copy_item "$OPENCODE_PKG_DIR/bin/opencode.exe" "$OC_STAGE/bin/opencode.exe"
    for b in opencode opencode2; do
      if [ -e "$NODE_DIR/bin/$b" ] || [ -L "$NODE_DIR/bin/$b" ]; then
        copy_item "$NODE_DIR/bin/$b" "$NODE_STAGE/bin/$b"
      fi
    done
  fi

  for b in node dsh dsh-tui; do
    [ -e "$NODE_STAGE/bin/$b" ] || die "staged bin entry is broken: $NODE_STAGE/bin/$b"
  done
  if [ -d "$NPM_PKG_DIR" ]; then
    for b in npm npx; do
      [ -e "$NODE_STAGE/bin/$b" ] || die "staged npm bin entry is broken: $NODE_STAGE/bin/$b"
    done
  fi
  if [ "$INCLUDE_OPENCODE" -eq 1 ]; then
    [ -e "$NODE_STAGE/bin/opencode" ] || die "staged opencode bin entry is broken: $NODE_STAGE/bin/opencode"
    [ -e "$NODE_STAGE/lib/node_modules/@opencode/cli/bin/opencode.exe" ] || die "staged opencode binary is missing"
  fi

  write_tools_installer "$TOOLS_ROOT/install-offline-tools.sh"
  write_tools_readme "$TOOLS_ROOT/README.md"
fi

if [ "$TOOLS_ONLY" -eq 0 ]; then
  PROFILE_BASENAME="dsh-tui-offline-profile-${PROFILE_TUI_VERSION}-linux-x64"
  PROFILE_ROOT="$STAGE_DIR/$PROFILE_BASENAME"
  PROFILE_STAGE="$PROFILE_ROOT/profile"
  info "Staging profile bundle: dsh-tui $PROFILE_TUI_VERSION"
  mkdir -p "$PROFILE_STAGE"

  for rel in package.json cordis.yml pnpm-lock.yaml pnpm-workspace.yaml; do
    [ -f "$PROFILE_DIR/$rel" ] || die "missing profile file: $PROFILE_DIR/$rel"
    copy_item "$PROFILE_DIR/$rel" "$PROFILE_STAGE/$rel"
  done
  # Never copy the local user's cordis.patch.yml; ship a clean empty template.
  cat > "$PROFILE_STAGE/cordis.patch.yml" <<'PATCH_EOF'
# Your patch layer for this dsh profile, applied after every bundle layer:
# a top-level YAML array of loader patch entries (id-targeted config
# overrides, disables, and insert lists; `!!js` expressions allowed).
[]
PATCH_EOF
  chmod 644 "$PROFILE_STAGE/cordis.patch.yml"
  copy_item "$PROFILE_DIR/node_modules" "$PROFILE_STAGE/node_modules"
  # Local pnpm metadata contains machine-specific absolute store paths.
  rm -f -- "$PROFILE_STAGE/node_modules/.modules.yaml"
  assert_in_stage "$PROFILE_STAGE/node_modules"

  if [ "${#OC_THEME_FILES[@]}" -gt 0 ]; then
    THEMES_STAGE="$PROFILE_ROOT/themes"
    mkdir -p "$THEMES_STAGE"
    for theme in "${OC_THEME_FILES[@]}"; do
      copy_item "$theme" "$THEMES_STAGE/$(basename "$theme")"
    done
    assert_in_stage "$THEMES_STAGE"
    info "Staged OC themes: ${OC_THEME_FILES[*]##*/}"
  fi

  write_profile_installer "$PROFILE_ROOT/install-offline-profile.sh"
  write_profile_readme "$PROFILE_ROOT/README.md"
fi

package_one() {
  local basename="$1"
  local tarball="$basename.tar.gz"
  local tmp_tar="$OUT_DIR/.$tarball.tmp.$$"
  info "Creating $tarball ..."
  tar -C "$STAGE_DIR" -czf "$tmp_tar" "$basename"
  mv -f -- "$tmp_tar" "$OUT_DIR/$tarball"
  (cd "$OUT_DIR" && sha256sum "$tarball" > "$tarball.sha256")
  info "Wrote $OUT_DIR/$tarball ($(du -h "$OUT_DIR/$tarball" | cut -f1))"
  cat "$OUT_DIR/$tarball.sha256"
}

if [ "$PROFILE_ONLY" -eq 0 ]; then
  package_one "$TOOLS_BASENAME"
fi
if [ "$TOOLS_ONLY" -eq 0 ]; then
  package_one "$PROFILE_BASENAME"
fi

if [ -f "$SCRIPT_DIR/install-offline.sh" ]; then
  cp -f -- "$SCRIPT_DIR/install-offline.sh" "$OUT_DIR/install-offline.sh"
  chmod 755 "$OUT_DIR/install-offline.sh"
fi

cat <<EOF

[package-offline] Done.
Output directory: $OUT_DIR
Copy the whole output directory to the offline Linux x64 machine and run:
  cd <copied-directory>
  ./install-offline.sh

Or install the generated bundle(s) manually:
EOF
if [ "$PROFILE_ONLY" -eq 0 ]; then
  cat <<EOF
  tar -xzf $TOOLS_BASENAME.tar.gz
  cd $TOOLS_BASENAME && ./install-offline-tools.sh
  cd ..
EOF
fi
if [ "$TOOLS_ONLY" -eq 0 ]; then
  cat <<EOF
  tar -xzf $PROFILE_BASENAME.tar.gz
  cd $PROFILE_BASENAME && ./install-offline-profile.sh
EOF
fi
