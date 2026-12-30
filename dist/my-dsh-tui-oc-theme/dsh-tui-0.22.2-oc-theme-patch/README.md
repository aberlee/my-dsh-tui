# dsh-TUI 0.22.2 OC 主题 Patch 包

适用版本：`@deepseek-harness-tui/dsh-tui@0.22.2`（上游 tag `v0.22.2`，commit `8f7445c`）。

这个包为 dsh-TUI 0.22.2 增加可选的 Markdown / 语法 / 用户提示配色能力，并附带两套 OC 风格静态主题 `oc-dark` 与 `oc-light`。

## 特性

- 新增主题键：`syntaxDefault`、`markdownListMarker`、`markdownStrong`、`markdownEmphasis`、`markdownHeading`、`userPromptBackground`、`promptGlyph`
- Markdown 标题、加粗、斜体、列表标记可单独配色；代码默认 token 可单独配色
- 设置 `userPromptBackground` 后，用户提示与滚动置顶提示头显示为三行面板（仅左侧 `promptBorder` 边框、上下留白）；`promptGlyph` 为 `❯ ` 前缀着色
- 内置主题不设置新键时保持旧行为；未启用新键的主题不受影响
- 附带 `oc-dark` / `oc-light`：`promptBorder` 与 `promptGlyph` 统一为蓝色（深色 `#7699FE`，浅色 `#6C8FFE`），用户提示面板背景分别为 `#141414` / `#F2F2F2`

## 包内容

```text
dsh-tui-0.22.2-oc-theme-patch/
├── README.md
├── SHA256SUMS
├── install-quick.sh
├── uninstall-quick.sh
├── patches/
│   ├── installed-profile-0.22.2.patch   # 直接修补已安装的 0.22.2 构建产物（免编译）
│   └── 0001-source-v0.22.2.patch        # 针对 v0.22.2 源码的 git 补丁
└── themes/
    ├── oc-dark.json
    └── oc-light.json
```

## 方式一：快速安装（免编译，适合已安装 0.22.2 的用户）

前置条件：
- 已安装 `dsh-tui` 0.22.2（profile 包位于 `~/.dsh/profiles/dsh-tui/node_modules/@deepseek-harness-tui/dsh-tui`，可用 `DSH_HOME` 指定其他 DSH 目录）
- 已安装 `git` 和 `node`

```bash
tar -xzf dsh-tui-0.22.2-oc-theme-patch.tar.gz
cd dsh-tui-0.22.2-oc-theme-patch
./install-quick.sh
```

脚本会：
1. 检查目标包确实是 `@deepseek-harness-tui/dsh-tui@0.22.2`
2. 把原来的 7 个构建文件备份到 `~/.dsh-tui/oc-theme-backup/0.22.2/profile/`
3. 应用 `patches/installed-profile-0.22.2.patch` 并执行 `node --check`
4. 把 `oc-dark.json` / `oc-light.json` 安装到 `~/.dsh-tui/themes/`（已有同名主题会先备份）

重启 dsh-tui 后即可使用：

```bash
DSH_TUI_THEME=oc-dark dsh-tui    # 或 oc-light
# 也可以在 TUI 内执行：/theme oc-dark 或 /theme oc-light
```

自定义路径：

```bash
./install-quick.sh --target /path/to/@deepseek-harness-tui/dsh-tui
# 或使用环境变量：DSH_HOME / DSH_TUI_PKG / DSH_TUI_THEMES_DIR / OC_THEME_BACKUP_DIR
```

卸载（恢复代码文件并还原/移除主题）：

```bash
./uninstall-quick.sh
# 保留主题目录不动：./uninstall-quick.sh --keep-themes
```

注意：`/update`、重装或升级 dsh-tui 会覆盖 profile 内的代码补丁；升级后需重新执行 `install-quick.sh`（若仍是 0.22.2），或者采用方式二维护对应版本的源码分支。静态主题位于 `~/.dsh-tui/themes/`，不会随升级丢失。

## 方式二：从源码构建（推荐开发者 / 需要可复现构建）

前置条件：Node `^22.19 || >=24`、pnpm 11、git。

```bash
git clone --branch v0.22.2 --depth 1 https://github.com/ccch1mneyyy/dsh-TUI.git
cd dsh-TUI
git apply /path/to/dsh-tui-0.22.2-oc-theme-patch/patches/0001-source-v0.22.2.patch
pnpm install --frozen-lockfile
pnpm build

mkdir -p ~/.dsh-tui/themes
cp /path/to/dsh-tui-0.22.2-oc-theme-patch/themes/oc-*.json ~/.dsh-tui/themes/

node scripts/sync-profile.mjs
node scripts/sync-profile.mjs --check
```

`sync-profile.mjs` 会把构建产物同步到 profile 里的 dsh-tui 包（默认 `$DSH_HOME/profiles/dsh-tui/node_modules/@deepseek-harness-tui/dsh-tui`）。如果你的启动器实际加载的是其他目录，可加 `--target <包目录>` 指定。

可选验证：

```bash
node --import tsx/esm scripts/verify-themes.mjs
node --import tsx/esm scripts/verify-markdown-token-coverage.ts
node --import tsx/esm scripts/verify-theme-prompt-panel.tsx
node --import tsx/esm scripts/verify-effort-ignition.tsx
```

## 快速安装 vs 源码构建

- **快速安装**：不依赖 pnpm/源码构建，适合只想马上使用的 0.22.2 用户；但补丁针对公开发布的 0.22.2 构建产物，如果目标包被重新打包或版本不是 0.22.2，会拒绝应用。
- **源码构建**：更干净、可复现、包含聚焦回归测试，适合开发者或需要长期维护 release 分支的用户。

## 注意事项

- 本包仅面向 `dsh-tui 0.22.2`。升级到其他版本时，本包里的补丁不保证直接适用。
- 快速安装脚本会先校验再修改，并保留备份；修改失败可用 `uninstall-quick.sh` 或备份恢复。
- 本包是本地/社区分发补丁，不代表上游 dsh-TUI 官方认可或已合入；使用与再分发请遵守 dsh-TUI 项目及其依赖的许可证。
