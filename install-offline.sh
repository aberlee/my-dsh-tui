#!/usr/bin/env bash
# One-click installer for the dsh-tui offline tools + profile bundles.
#
# Put this script next to the two archives (as produced in dist/my-dsh-tui-offline/) and run:
#   ./install-offline.sh
# It verifies checksums, extracts both archives to a temporary directory, runs
# the bundled tools installer followed by the profile installer, and cleans up.
# The bundled installers check for running processes (opencode service, dsh,
# dsh-tui, etc.) using the target runtime/profile before modifying anything.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEARCH_DIR=""
ROOT_DIR=""
PROFILE_DIR_OPT=""
SKIP_CHECKSUM=0
ALLOW_RUNNING=0
POSITIONAL=()

info() { printf '[install-offline] %s\n' "$*"; }
warn() { printf '[install-offline] WARN: %s\n' "$*" >&2; }
die() { printf '[install-offline] ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: ./install-offline.sh [options] [<tools.tar.gz> [<profile.tar.gz>]]

One-click offline install/upgrade for the dsh-tui tools and profile bundles.
Without archive arguments, it looks for exactly one tools bundle and one profile
bundle in the script directory (falling back to the current directory).

Options:
  --dir <dir>           Directory containing both archives
  --root <dir>          Install root for Node runtime (default: $HOME)
  --profile-dir <dir>   Profile target (default: ${DSH_HOME:-$HOME/.dsh}/profiles/dsh-tui)
  --skip-checksum       Skip .sha256 verification
  --allow-running       Upgrade even if the target runtime/profile is in use
  --help                Show this help

The bundled installers still back up an existing runtime/profile and preserve
existing cordis.patch.yml, .plugin-manager, sessions, credentials, and ~/.dsh-tui.
Bundled OC theme JSONs are installed into ~/.dsh-tui/themes when missing.
They refuse to replace a runtime/profile that is being used by running processes
(for example the opencode background service or open dsh/dsh-tui sessions) unless
--allow-running is given.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dir)
      [ $# -ge 2 ] || { echo "ERROR: --dir needs a directory" >&2; exit 2; }
      SEARCH_DIR="$2"; shift 2 ;;
    --root)
      [ $# -ge 2 ] || { echo "ERROR: --root needs a directory" >&2; exit 2; }
      ROOT_DIR="$2"; shift 2 ;;
    --profile-dir)
      [ $# -ge 2 ] || { echo "ERROR: --profile-dir needs a directory" >&2; exit 2; }
      PROFILE_DIR_OPT="$2"; shift 2 ;;
    --skip-checksum)
      SKIP_CHECKSUM=1; shift ;;
    --allow-running)
      ALLOW_RUNNING=1; shift ;;
    --help|-h)
      usage; exit 0 ;;
    --)
      shift
      while [ $# -gt 0 ]; do POSITIONAL+=("$1"); shift; done ;;
    -*)
      echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
    *)
      POSITIONAL+=("$1"); shift ;;
  esac
done

command -v tar >/dev/null 2>&1 || die "tar is required"
if [ "$SKIP_CHECKSUM" -eq 0 ]; then
  command -v sha256sum >/dev/null 2>&1 || die "sha256sum is required (or pass --skip-checksum)"
fi

if [ -z "$SEARCH_DIR" ]; then
  shopt -s nullglob
  script_tools=("$SCRIPT_DIR"/dsh-tui-offline-tools-*-linux-x64.tar.gz)
  script_profiles=("$SCRIPT_DIR"/dsh-tui-offline-profile-*-linux-x64.tar.gz)
  cwd_tools=("$PWD"/dsh-tui-offline-tools-*-linux-x64.tar.gz)
  cwd_profiles=("$PWD"/dsh-tui-offline-profile-*-linux-x64.tar.gz)
  shopt -u nullglob
  if [ "${#script_tools[@]}" -gt 0 ] || [ "${#script_profiles[@]}" -gt 0 ]; then
    SEARCH_DIR="$SCRIPT_DIR"
  elif [ "${#cwd_tools[@]}" -gt 0 ] || [ "${#cwd_profiles[@]}" -gt 0 ]; then
    SEARCH_DIR="$PWD"
  else
    SEARCH_DIR="$SCRIPT_DIR"
  fi
fi
[ -d "$SEARCH_DIR" ] || die "archive directory not found: $SEARCH_DIR"
SEARCH_DIR="$(cd "$SEARCH_DIR" && pwd)"

shopt -s nullglob
tools_candidates=("$SEARCH_DIR"/dsh-tui-offline-tools-*-linux-x64.tar.gz)
profile_candidates=("$SEARCH_DIR"/dsh-tui-offline-profile-*-linux-x64.tar.gz)
shopt -u nullglob

TOOLS_ARCHIVE=""
PROFILE_ARCHIVE=""
if [ "${#POSITIONAL[@]}" -gt 2 ]; then
  die "too many positional arguments (expected at most tools and profile archives)"
elif [ "${#POSITIONAL[@]}" -eq 2 ]; then
  TOOLS_ARCHIVE="${POSITIONAL[0]}"
  PROFILE_ARCHIVE="${POSITIONAL[1]}"
elif [ "${#POSITIONAL[@]}" -eq 1 ]; then
  arg="${POSITIONAL[0]}"
  case "$(basename "$arg")" in
    dsh-tui-offline-tools-*.tar.gz)
      TOOLS_ARCHIVE="$arg" ;;
    dsh-tui-offline-profile-*.tar.gz)
      PROFILE_ARCHIVE="$arg" ;;
    *)
      die "cannot identify archive type from filename: $arg (expected dsh-tui-offline-tools-*.tar.gz or dsh-tui-offline-profile-*.tar.gz)" ;;
  esac
fi

pick_candidate() {
  local kind="$1" current="$2"
  shift 2
  local candidates=("$@")
  if [ -n "$current" ]; then
    printf '%s\n' "$current"
    return
  fi
  if [ "${#candidates[@]}" -eq 0 ]; then
    die "no $kind archive found in $SEARCH_DIR; pass the archive path explicitly"
  fi
  if [ "${#candidates[@]}" -gt 1 ]; then
    echo "ERROR: multiple $kind archives found in $SEARCH_DIR:" >&2
    printf '  %s\n' "${candidates[@]}" >&2
    echo "Pass the desired archive path explicitly (or use --dir)." >&2
    exit 1
  fi
  printf '%s\n' "${candidates[0]}"
}

TOOLS_ARCHIVE="$(pick_candidate "tools" "$TOOLS_ARCHIVE" "${tools_candidates[@]}")"
PROFILE_ARCHIVE="$(pick_candidate "profile" "$PROFILE_ARCHIVE" "${profile_candidates[@]}")"

verify_archive() {
  local archive="$1" dir base
  [ -f "$archive" ] || die "archive not found: $archive"
  dir="$(cd "$(dirname "$archive")" && pwd)"
  base="$(basename "$archive")"
  if [ "$SKIP_CHECKSUM" -eq 1 ]; then
    return 0
  fi
  if [ -f "$dir/$base.sha256" ]; then
    info "Verifying checksum: $base"
    (cd "$dir" && sha256sum -c "$base.sha256" >/dev/null) || die "checksum mismatch: $archive"
  else
    warn "checksum file not found: $dir/$base.sha256 (skipping)"
  fi
}

verify_archive "$TOOLS_ARCHIVE"
verify_archive "$PROFILE_ARCHIVE"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dsh-tui-offline-install.XXXXXX")"
cleanup() { rm -rf -- "$TMP_DIR"; }
trap cleanup EXIT

mkdir -p "$TMP_DIR/tools" "$TMP_DIR/profile"
info "Extracting tools bundle: $TOOLS_ARCHIVE"
tar -xzf "$TOOLS_ARCHIVE" -C "$TMP_DIR/tools"
info "Extracting profile bundle: $PROFILE_ARCHIVE"
tar -xzf "$PROFILE_ARCHIVE" -C "$TMP_DIR/profile"

TOOLS_INSTALLER="$(find "$TMP_DIR/tools" -maxdepth 4 -type f -name install-offline-tools.sh -print -quit)"
PROFILE_INSTALLER="$(find "$TMP_DIR/profile" -maxdepth 4 -type f -name install-offline-profile.sh -print -quit)"
[ -n "$TOOLS_INSTALLER" ] || die "install-offline-tools.sh not found inside tools archive"
[ -n "$PROFILE_INSTALLER" ] || die "install-offline-profile.sh not found inside profile archive"

info "Installing tools bundle..."
TOOLS_ARGS=()
[ -n "$ROOT_DIR" ] && TOOLS_ARGS+=(--root "$ROOT_DIR")
[ "$ALLOW_RUNNING" -eq 1 ] && TOOLS_ARGS+=(--allow-running)
"$TOOLS_INSTALLER" ${TOOLS_ARGS[@]+"${TOOLS_ARGS[@]}"}

info "Installing profile bundle..."
PROFILE_ARGS=()
[ -n "$PROFILE_DIR_OPT" ] && PROFILE_ARGS+=(--target "$PROFILE_DIR_OPT")
[ "$ALLOW_RUNNING" -eq 1 ] && PROFILE_ARGS+=(--allow-running)
"$PROFILE_INSTALLER" ${PROFILE_ARGS[@]+"${PROFILE_ARGS[@]}"}

cat <<EOF

[install-offline] All done.
Open a new terminal or run:
  source "$HOME/.bashrc"

Then verify:
  node --version && dsh --version && opencode --version && dsh-tui version
EOF
