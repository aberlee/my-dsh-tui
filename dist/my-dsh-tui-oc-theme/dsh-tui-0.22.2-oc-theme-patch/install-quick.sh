#!/usr/bin/env bash
# Quick installer for the dsh-tui 0.22.2 OC theme patch (no source build needed).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATCH="$SCRIPT_DIR/patches/installed-profile-0.22.2.patch"
THEMES_SRC="$SCRIPT_DIR/themes"
TARGET="${DSH_TUI_PKG:-${DSH_HOME:-$HOME/.dsh}/profiles/dsh-tui/node_modules/@deepseek-harness-tui/dsh-tui}"
THEMES_DIR="${DSH_TUI_THEMES_DIR:-$HOME/.dsh-tui/themes}"
BACKUP_DIR="${OC_THEME_BACKUP_DIR:-$HOME/.dsh-tui/oc-theme-backup/0.22.2}"
EXPECTED_VERSION="0.22.2"
FILES=(
  lib/bundle/chunks/chunk-32SUL3GG.js
  lib/bundle/chunks/chunk-4UQTAZ4L.js
  lib/bundle/chunks/chunk-GYMGQVII.js
  lib/bundle/dsh-adapter/plugin.js
  lib/types/theme.d.ts
  lib/types/components/messages/UserPromptMessage.d.ts
  lib/types/components/EffortChargeGlyph.d.ts
)

usage() {
  cat <<'EOF'
Usage: ./install-quick.sh [--target <dsh-tui-package-dir>]

Applies the compiled-code patch to an installed @deepseek-harness-tui/dsh-tui 0.22.2
package and installs oc-dark / oc-light into ~/.dsh-tui/themes/.

Environment overrides:
  DSH_HOME                  DSH home directory (default: ~/.dsh)
  DSH_TUI_PKG              Installed package directory (overrides --target)
  DSH_TUI_THEMES_DIR       Static theme directory (default: ~/.dsh-tui/themes)
  OC_THEME_BACKUP_DIR      Backup directory (default: ~/.dsh-tui/oc-theme-backup/0.22.2)

Requirements: git, node (for package check and node --check), and an installed
dsh-tui 0.22.2 package whose compiled files match the public 0.22.2 release.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --target)
      [ $# -ge 2 ] || { echo "ERROR: --target needs a directory" >&2; exit 2; }
      TARGET="$2"; shift 2 ;;
    --help|-h)
      usage; exit 0 ;;
    *)
      echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

command -v git >/dev/null 2>&1 || { echo "ERROR: git is required" >&2; exit 1; }
command -v node >/dev/null 2>&1 || { echo "ERROR: node is required" >&2; exit 1; }
[ -f "$PATCH" ] || { echo "ERROR: patch not found: $PATCH" >&2; exit 1; }
[ -f "$TARGET/package.json" ] || {
  echo "ERROR: installed dsh-tui package not found: $TARGET" >&2
  echo "Set DSH_HOME or pass --target <package-dir>." >&2
  exit 1
}

PKG_NAME="$(node -e 'console.log(require(process.argv[1]).name || "")' "$TARGET/package.json")"
PKG_VERSION="$(node -e 'console.log(require(process.argv[1]).version || "")' "$TARGET/package.json")"
if [ "$PKG_NAME" != "@deepseek-harness-tui/dsh-tui" ] || [ "$PKG_VERSION" != "$EXPECTED_VERSION" ]; then
  echo "ERROR: this patch is for @deepseek-harness-tui/dsh-tui $EXPECTED_VERSION, found $PKG_NAME@$PKG_VERSION" >&2
  exit 1
fi

echo "Target package: $TARGET ($PKG_NAME@$PKG_VERSION)"

if (cd "$TARGET" && git apply --reverse --check "$PATCH" >/dev/null 2>&1); then
  echo "Code patch already applied; skipping compiled-code patch."
else
  (cd "$TARGET" && git apply --check "$PATCH") || {
    echo "ERROR: compiled-code patch does not apply cleanly to this installed package." >&2
    echo "It must match the public dsh-tui 0.22.2 build; use the source-patch method instead." >&2
    exit 1
  }
  for rel in "${FILES[@]}"; do
    if [ ! -f "$BACKUP_DIR/profile/$rel" ]; then
      mkdir -p "$BACKUP_DIR/profile/$(dirname "$rel")"
      cp -p "$TARGET/$rel" "$BACKUP_DIR/profile/$rel"
    fi
  done
  (cd "$TARGET" && git apply "$PATCH")
  echo "Applied compiled-code patch (originals backed up under $BACKUP_DIR/profile)."
fi

for rel in \
  lib/bundle/chunks/chunk-32SUL3GG.js \
  lib/bundle/chunks/chunk-4UQTAZ4L.js \
  lib/bundle/chunks/chunk-GYMGQVII.js \
  lib/bundle/dsh-adapter/plugin.js; do
  node --check "$TARGET/$rel"
done
echo "JavaScript syntax check passed."

mkdir -p "$THEMES_DIR"
for theme in oc-dark.json oc-light.json; do
  src="$THEMES_SRC/$theme"
  dst="$THEMES_DIR/$theme"
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    echo "Theme already up to date: $dst"
    continue
  fi
  if [ -f "$dst" ]; then
    mkdir -p "$BACKUP_DIR/themes"
    if [ ! -f "$BACKUP_DIR/themes/$theme" ]; then
      cp -p "$dst" "$BACKUP_DIR/themes/$theme"
    fi
    echo "Backed up existing theme: $BACKUP_DIR/themes/$theme"
  fi
  cp "$src" "$dst"
  chmod 644 "$dst"
  echo "Installed theme: $dst"
done

cat <<EOF

Done. Restart dsh-tui and select a theme:
  DSH_TUI_THEME=oc-dark dsh-tui      # or: oc-light
  # inside dsh-tui: /theme oc-dark   (or /theme oc-light)

Themes are stored in: $THEMES_DIR (they survive dsh-tui updates/reinstalls)
Backups are stored in: $BACKUP_DIR
Uninstall the code patch with: "$SCRIPT_DIR/uninstall-quick.sh"
EOF
