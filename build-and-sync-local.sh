#!/usr/bin/env bash
# Rebuild the current release-based local branch, run focused theme regressions,
# and sync the built package into the local dsh-tui profile.
set -euo pipefail

REPO="${DSH_TUI_REPO:-/mnt/data/xiaoboli/dsh/dsh-TUI}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/mnt/data/xiaoboli/.cache/pnpm-runtime}"
mkdir -p "$RUNTIME_DIR"
chmod 700 "$RUNTIME_DIR" 2>/dev/null || true
export XDG_RUNTIME_DIR="$RUNTIME_DIR"

cd "$REPO"
echo "== branch: $(git branch --show-current) @ $(git rev-parse --short HEAD) =="

echo '== pnpm install =='
pnpm install --frozen-lockfile

echo '== pnpm build =='
pnpm build

echo '== focused theme regressions =='
node --import tsx/esm scripts/verify-themes.mjs
node --import tsx/esm scripts/verify-markdown-token-coverage.ts
node --import tsx/esm scripts/verify-theme-prompt-panel.tsx
node --import tsx/esm scripts/verify-effort-ignition.tsx

echo '== sync built package into local profile =='
node scripts/sync-profile.mjs
node scripts/sync-profile.mjs --check
echo '== done; restart dsh-tui to use the updated build =='
