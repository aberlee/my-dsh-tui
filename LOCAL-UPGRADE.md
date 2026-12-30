# OC 主题本地自用 / release 升级清单

## 当前状态（基于 v0.22.1）

- 仓库：`/mnt/data/xiaoboli/dsh/dsh-TUI`
- 本地长期分支：`local/oc-theme`
  - 基线：release tag `v0.22.1`（commit `e16ced9`）
  - 唯一本地提交：`c9327b2 local(theme): add OC prompt panel and markdown color support`
  - 只包含运行时源码和聚焦回归，不含 README/guide/run-ci-group 等易冲突文件
- 静态主题（升级不会丢，无需重新打补丁）：
  - `/mnt/data/xiaoboli/.dsh-tui/themes/oc-dark.json`
  - `/mnt/data/xiaoboli/.dsh-tui/themes/oc-light.json`
- 当前安装环境已通过 `node scripts/sync-profile.mjs` 与源码构建同步；
  `node scripts/sync-profile.mjs --check` 显示 0 个差异。
- 备份：
  - `backup-profile-dsh-tui-0.22.1.tar.gz`：最初 0.22.1 profile 包的 7 个被手改文件
  - `backup-profile-before-source-sync-0.22.1.tar.gz`：切换到源码构建前整个 profile 包（不含 node_modules）
- 上游提案分支仍保留在 fork（仅用于将来维护者认可后提交 PR）：
  - `feat/theme-extension-keys`
  - `docs/oc-theme-examples`

## 上游提案跟踪

- Discussion #2331：<https://github.com/ccch1mneyyy/dsh-TUI/discussions/2331>
- 标题：扩展主题配色能力：Markdown 强调色、语法默认色与用户提示面板（附 OC 风格示例主题）
- 状态：已发布，等待维护者回复/决定（最近检查 2026-12-30 09:58：0 条回复，1 位参与者）
- 维护者接受后的动作：按维护者要求创建或关联 tracking issue；确认 PR 资格后再使用 fork 分支
  `feat/theme-extension-keys`（通用能力）和 `docs/oc-theme-examples`（示例主题）。

## 升级到新 release

1. 获取新 release tag（网络不稳时可重试，或改从 GitHub API/源码包获取）：

   ```sh
   cd /mnt/data/xiaoboli/dsh/dsh-TUI
   git fetch origin refs/tags/vX.Y.Z:refs/tags/vX.Y.Z --depth 1
   ```

2. 基于新 tag 建分支，cherry-pick 本地唯一提交并解决冲突：

   ```sh
   git switch -c local/oc-theme-vX.Y.Z vX.Y.Z
   git cherry-pick local/oc-theme
   ```

   可能冲突的文件：
   `src/theme.ts`、`src/terminal-utils/markdown.ts`、
   `src/terminal-utils/syntaxTheme.ts`、`src/components/EffortChargeGlyph.tsx`、
   `src/components/messages/UserPromptMessage.tsx`、`src/screens/Chat.tsx`，
   以及 `scripts/verify-*.{mjs,ts,tsx}`。若新版本已经内置同类能力，可直接放弃本地提交，只保留主题 JSON。

3. 构建、跑回归并同步到 profile（也可直接执行 `./build-and-sync-local.sh`）：

   ```sh
   export XDG_RUNTIME_DIR=/mnt/data/xiaoboli/.cache/pnpm-runtime
   pnpm install --frozen-lockfile
   pnpm build
   node --import tsx/esm scripts/verify-themes.mjs
   node --import tsx/esm scripts/verify-markdown-token-coverage.ts
   node --import tsx/esm scripts/verify-theme-prompt-panel.tsx
   node --import tsx/esm scripts/verify-effort-ignition.tsx
   node scripts/sync-profile.mjs
   node scripts/sync-profile.mjs --check
   ```

4. 重启 dsh-tui，用 `DSH_TUI_THEME=oc-dark` / `oc-light` 检查用户提示面板、
   Markdown 与代码颜色。确认无误后，可把旧本地分支保留作回滚点。

## 仅被 `/update` 覆盖、版本没变时

不需要重新编译，直接在对应 release 分支执行：

```sh
cd /mnt/data/xiaoboli/dsh/dsh-TUI
node scripts/sync-profile.mjs
node scripts/sync-profile.mjs --check
```

`/update` 若升级到了更新版本，则按上面的新 release 流程先更新本地分支。
