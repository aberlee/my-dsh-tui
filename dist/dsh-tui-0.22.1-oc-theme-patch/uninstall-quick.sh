#!/usr/bin/env bash
# Uninstaller for the dsh-tui 0.22.1 OC theme patch.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATCH="$SCRIPT_DIR/patches/installed-profile-0.22.1.patch"
THEMES_SRC="$SCRIPT_DIR/themes"
TARGET="${DSH_TUI_PKG:-${DSH_HOME:-$HOME/.dsh}/profiles/dsh-tui/node_modules/@deepseek-harness-tui/dsh-tui}"
THEMES_DIR="${DSH_TUI_THEMES_DIR:-$HOME/.dsh-tui/themes}"
BACKUP_DIR="${OC_THEME_BACKUP_DIR:-$HOME/.dsh-tui/oc-theme-backup/0.22.1}"
KEEP_THEMES=0
FILES=(
  lib/bundle/chunks/chunk-L7U3GHRA.js
  lib/bundle/chunks/chunk-4UQTAZ4L.js
  lib/bundle/chunks/chunk-GYMGQVII.js
  lib/bundle/dsh-adapter/plugin.js
  lib/types/theme.d.ts
  lib/types/components/messages/UserPromptMessage.d.ts
  lib/types/components/EffortChargeGlyph.d.ts
)

usage() {
  cat <<'EOF'
Usage: ./uninstall-quick.sh [--keep-themes] [--target <dsh-tui-package-dir>]

Restores the 7 compiled/type files from the backup made by install-quick.sh.
By default, also restores/removes oc-dark.json and oc-light.json:
  - if a pre-existing theme was backed up, it is restored;
  - otherwise the theme is removed only when it is still identical to the bundled copy;
  - modified themes are left in place.
Use --keep-themes to leave ~/.dsh-tui/themes/ untouched.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --target)
      [ $# -ge 2 ] || { echo "ERROR: --target needs a directory" >&2; exit 2; }
      TARGET="$2"; shift 2 ;;
    --keep-themes)
      KEEP_THEMES=1; shift ;;
    --help|-h)
      usage; exit 0 ;;
    *)
      echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

command -v git >/dev/null 2>&1 || { echo "ERROR: git is required" >&2; exit 1; }
[ -f "$TARGET/package.json" ] || { echo "ERROR: installed dsh-tui package not found: $TARGET" >&2; exit 1; }

if [ -d "$BACKUP_DIR/profile" ]; then
  restored=0
  for rel in "${FILES[@]}"; do
    if [ -f "$BACKUP_DIR/profile/$rel" ]; then
      mkdir -p "$TARGET/$(dirname "$rel")"
      rm -f "$TARGET/$rel"
      cp -p "$BACKUP_DIR/profile/$rel" "$TARGET/$rel"
      restored=$((restored + 1))
    fi
  done
  if [ "$restored" -eq "${#FILES[@]}" ]; then
    echo "Restored $restored files from $BACKUP_DIR/profile."
  else
    echo "WARNING: backup is incomplete ($restored/${#FILES[@]} files restored)." >&2
    exit 1
  fi
elif (cd "$TARGET" && git apply --reverse --check "$PATCH" >/dev/null 2>&1); then
  (cd "$TARGET" && git apply --reverse "$PATCH")
  echo "No backup found; reversed the compiled-code patch in place."
else
  echo "ERROR: no backup found at $BACKUP_DIR/profile and the code patch is not applied." >&2
  exit 1
fi

if [ "$KEEP_THEMES" -eq 0 ]; then
  for theme in oc-dark.json oc-light.json; do
    dst="$THEMES_DIR/$theme"
    if [ -f "$BACKUP_DIR/themes/$theme" ]; then
      cp -p "$BACKUP_DIR/themes/$theme" "$dst"
      echo "Restored previous theme: $dst"
    elif [ -f "$dst" ] && cmp -s "$dst" "$THEMES_SRC/$theme"; then
      rm -f "$dst"
      echo "Removed installed theme: $dst"
    elif [ -f "$dst" ]; then
      echo "Kept modified theme: $dst"
    fi
  done
fi

echo "Uninstall complete. Restart dsh-tui to load the restored files."
