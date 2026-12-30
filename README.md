# dsh-TUI OC Theme Patch

面向 [dsh-TUI](https://github.com/ccch1mneyyy/dsh-TUI) 的 OC 风格主题与主题配色能力扩展。

- **当前适配版本**：dsh-TUI `0.22.1`（上游 tag `v0.22.1`，commit `e16ced9`）
- **对应上游提案**：[Discussion #2331](https://github.com/ccch1mneyyy/dsh-TUI/discussions/2331)
- **当前版本 tag**：`v0.22.1`

## 功能

- 主题新增 7 个可选配色键：`syntaxDefault`、`markdownListMarker`、`markdownStrong`、`markdownEmphasis`、`markdownHeading`、`userPromptBackground`、`promptGlyph`
- Markdown 标题/强调/列表标记、代码默认 token、用户提示面板、`❯` 前缀可独立配色
- 内置主题不设置新键时保持旧行为，不影响切换内置主题
- 附带 OC 风格静态主题 `oc-dark` / `oc-light`（`promptBorder` 与 `promptGlyph` 统一为蓝色）

## 仓库内容

| 路径 | 说明 |
| --- | --- |
| `dist/dsh-tui-0.22.1-oc-theme-patch/` | 可分发 patch 包源文件：安装/卸载脚本、两种补丁、主题 JSON、README、`SHA256SUMS` |
| `LOCAL-UPGRADE.md` | 本地自用与后续 release 升级清单 |
| `build-and-sync-local.sh` | 本地 release 分支构建、聚焦回归与 `sync-profile` 一键脚本 |
| `discussion-idea.md` | 上游 Idea 提案稿 |
| `dsh-tui-code.patch` / `oc-themes.patch` | 早期手动补丁文件备份 |

本地测试输出、profile 备份、生成的压缩包（`dist/*.tar.gz`、`dist/*.zip`）已被 `.gitignore` 忽略，不纳入版本管理。

## 使用方式

- **快速安装（免编译，已安装 dsh-tui 0.22.1）**：进入 `dist/dsh-tui-0.22.1-oc-theme-patch/`，执行 `./install-quick.sh`
- **从源码构建**：按 `dist/dsh-tui-0.22.1-oc-theme-patch/README.md` 的“方式二”应用源码补丁并运行 `pnpm build`、`sync-profile`

详细说明见 `dist/dsh-tui-0.22.1-oc-theme-patch/README.md`。

## 版本管理约定

- `main` 保存当前适配状态。
- 每个适配的 dsh-TUI release 对应一个 tag，例如 `v0.22.1`；若同一上游版本下需要修订补丁，可使用 `v0.22.1-oc.2` 这类 tag。
- 适配新 release 时：更新对应版本的补丁/主题/脚本和文档，提交后打新 tag；分发的压缩包按需重新生成，不提交到 Git。
