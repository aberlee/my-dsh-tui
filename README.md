# my-dsh-tui

个人维护的 dsh-TUI 相关工具与补丁集合，目前包含环境安装脚本与 OC 主题补丁。

## 环境安装脚本：`install-dsh-tui.sh`

在 Linux x64 上一键完成：

1. 从 nodejs.org 获取最新稳定版 Node.js 的 `linux-x64` 压缩包，校验 SHA-256 后解压到 `$HOME/node-v<version>-linux-x64`，并把其 `bin` 目录写入 shell 启动文件（`~/.bashrc`、`~/.profile`，存在时也包含 zsh 配置）的 PATH 管理块；
2. 使用该 Node 自带的 npm 全局安装最新版 `pnpm`；
3. 继续使用 npm 全局安装最新版 `@deepseek-ai/dsh` 和 `@deepseek-harness-tui/dsh-tui`。

用法：

```bash
chmod +x install-dsh-tui.sh
./install-dsh-tui.sh
source ~/.bashrc   # 或重新打开终端
```

说明：
- npm 全局包安装在该 Node 目录下（`$NPM_CONFIG_PREFIX` 指向解压目录），不需要 sudo。
- 可选环境变量：
  - `NODE_VERSION=vX.Y.Z`：安装指定 Node.js 版本（默认取官方 `latest` 稳定版）
  - `NODE_MIRROR=https://npmmirror.com/mirrors/node`：指定 Node.js 下载镜像
- 脚本可重复执行：已安装相同 Node 版本时会跳过下载/解压，PATH 管理块会原地更新而不会重复追加。
- 需要系统具备 `curl`（或 `wget`）、`tar`；缺少 `xz` 时自动回退到 `.tar.gz`。

## 离线打包脚本：`package-offline.sh`

在联网机器上把**当前本机**的 Node.js、dsh、dsh-tui 打成离线包，供 Linux x64 离线环境手动安装或升级：

```bash
./package-offline.sh
# 或指定输出目录：./package-offline.sh --out /path/to/out
```

默认在 `dist/my-dsh-tui-offline/` 生成两个压缩包（附 `.sha256` 校验文件）：

1. **工具包** `dsh-tui-offline-tools-node-<ver>-dsh-<ver>-dsh-tui-<ver>[-opencode-<ver>]-linux-x64.tar.gz`
   - `bin/node`、`npm`、`dsh`、`dsh-tui`/`dst` 命令入口
   - `lib/node_modules/npm`、`@deepseek-ai/dsh`（排除 `docs/`、`src/`）
   - `@deepseek-harness-tui/dsh-tui` 全局启动器最小文件（完整运行时在 profile 包）
   - 若本机装有 `@opencode/cli`，同时保留 `opencode` / `opencode2` 的最小运行文件（`bin/opencode.exe` + `package.json`，不包含其未使用的多平台 `node_modules` 二进制）；有 opencode 时文件名会带 `-opencode-<ver>`
   - 包内含 `install-offline-tools.sh` 与说明：复制运行时到 `$HOME`（或 `--root`）并写入 PATH 管理块
2. **Profile 包** `dsh-tui-offline-profile-<dsh-tui-ver>-linux-x64.tar.gz`
   - `profile/`：`package.json`、`cordis.yml`、`pnpm-lock.yaml`、`pnpm-workspace.yaml`、干净默认 `cordis.patch.yml`（`[]`）、`node_modules/`（排除 `.modules.yaml`）
   - 包内含 `install-offline-profile.sh`：安装/升级到 `${DSH_HOME:-$HOME/.dsh}/profiles/dsh-tui`，升级前备份旧 profile，并保留用户已有 `cordis.patch.yml` 与 `.plugin-manager/`
   - `themes/oc-*.json`：离线打包时会从对应版本的 `dist/my-dsh-tui-oc-theme/dsh-tui-<ver>-oc-theme-patch/themes/`（可用 `DSH_TUI_THEMES_DIR` 指定其他目录，否则回退到本机 `~/.dsh-tui/themes/`）收集 OC 主题 JSON；安装时放入 `${DSH_TUI_THEMES_DIR:-$HOME/.dsh-tui/themes}`，已有同名且内容不同的主题会保留不覆盖

不会打入本机运行数据与配置：`~/.dsh` 下的会话/凭据/storages、用户 `cordis.patch.yml`、`~/.dsh-tui`（偏好、历史、自定义/修改过的主题；仅附带上述 OC 主题 JSON）、`~/.config/opencode` / `~/.local/share/opencode` / `~/.cache/opencode`、`test-output/`、backup 文件等。`pnpm` 不包含在工具包中。

每次打包会清理输出目录中同类型的旧离线包（只保留当前版本 + `install-offline.sh`）；想保留旧版本请用 `--out` 指向其他目录。

离线机器安装步骤（工具包与 Profile 包都安装）：

```bash
cd dist/my-dsh-tui-offline
./install-offline.sh
```

一键脚本 `install-offline.sh` 会自动校验 `.sha256`、解压两个包到临时目录、依次运行工具包和 Profile 包安装脚本，结束后清理临时目录。支持 `--root <目录>`（Node 运行时安装根目录）、`--profile-dir <目录>`、`--dir <目录>`，也可以显式传入两个压缩包路径。若把 `dist/my-dsh-tui-offline/` 整个目录拷贝到离线机器，直接运行 `./install-offline.sh` 即可，无需手动解压。

升级已有环境时，安装脚本会先检查目标 runtime / profile 是否正被进程使用（例如后台 `opencode service`、正在运行的 `dsh` / `dsh-tui`）。检测到占用会**在修改任何文件前中止**并列出 PID 与命令，避免目录重命名失败或运行中进程继续使用旧文件；请先停止相关进程再重试（例如 `opencode service stop`、退出 dsh-tui 会话），必要时可加 `--allow-running` 强制继续（不推荐）。

也可以手动分别安装：

```bash
tar -xzf dsh-tui-offline-tools-*.tar.gz
cd dsh-tui-offline-tools-* && ./install-offline-tools.sh && cd ..
tar -xzf dsh-tui-offline-profile-*.tar.gz
cd dsh-tui-offline-profile-* && ./install-offline-profile.sh && cd ..
source ~/.bashrc
```

可用 `--tools-only` / `--profile-only` 只生成其中一个包；每个压缩包内都有独立 `README.md` 说明包含/排除项、升级与回滚方式。

## OC Theme Patch（dsh-TUI 0.22.2）

- **当前适配版本**：dsh-TUI `0.22.2`（上游 tag `v0.22.2`，commit `8f7445c`）
- **对应上游提案**：[Discussion #2331](https://github.com/ccch1mneyyy/dsh-TUI/discussions/2331)
- **当前版本 tag**：`v0.22.2`

### 功能

- 主题新增 7 个可选配色键：`syntaxDefault`、`markdownListMarker`、`markdownStrong`、`markdownEmphasis`、`markdownHeading`、`userPromptBackground`、`promptGlyph`
- Markdown 标题/强调/列表标记、代码默认 token、用户提示面板、`❯` 前缀可独立配色
- 内置主题不设置新键时保持旧行为，不影响切换内置主题
- 附带 OC 风格静态主题 `oc-dark` / `oc-light`（`promptBorder` 与 `promptGlyph` 统一为蓝色）

### 仓库内容

| 路径 | 说明 |
| --- | --- |
| `install-dsh-tui.sh` | Node.js + pnpm + dsh + dsh-tui 一键安装脚本 |
| `install-offline.sh` | 离线工具包 + Profile 包一键安装脚本 |
| `package-offline.sh` | 将本机 Node.js、dsh、dsh-tui 打包为离线工具包与 profile 包 |
| `dist/my-dsh-tui-oc-theme/dsh-tui-0.22.2-oc-theme-patch/` | 可分发 patch 包源文件：安装/卸载脚本、两种补丁、主题 JSON、README、`SHA256SUMS` |
| `LOCAL-UPGRADE.md` | 本地自用与后续 release 升级清单 |
| `build-and-sync-local.sh` | 本地 release 分支构建、聚焦回归与 `sync-profile` 一键脚本 |
| `discussion-idea.md` | 上游 Idea 提案稿 |
| `dsh-tui-code.patch` / `oc-themes.patch` | 早期手动补丁文件备份 |

本地测试输出、profile 备份、离线包输出（`dist/my-dsh-tui-offline/`）以及 OC 主题生成的压缩包（`dist/my-dsh-tui-oc-theme/*.tar.gz`、`*.zip`、`SHA256SUMS`）已被 `.gitignore` 忽略，不纳入版本管理；`dist/my-dsh-tui-oc-theme/dsh-tui-0.22.2-oc-theme-patch/` 源文件正常入库。

### 使用方式

- **快速安装（免编译，已安装 dsh-tui 0.22.2）**：进入 `dist/my-dsh-tui-oc-theme/dsh-tui-0.22.2-oc-theme-patch/`，执行 `./install-quick.sh`
- **从源码构建**：按 `dist/my-dsh-tui-oc-theme/dsh-tui-0.22.2-oc-theme-patch/README.md` 的“方式二”应用源码补丁并运行 `pnpm build`、`sync-profile`

详细说明见 `dist/my-dsh-tui-oc-theme/dsh-tui-0.22.2-oc-theme-patch/README.md`。

### 版本管理约定

- `main` 保存当前适配状态。
- OC 主题补丁适配的 dsh-TUI release 对应 tag，例如 `v0.22.2`；若同一上游版本下需要修订补丁，可使用 `v0.22.2-oc.2` 这类 tag。
- 适配新 release 时：更新对应版本的补丁/主题/脚本和文档，提交后打新 tag；分发的压缩包按需重新生成，不提交到 Git。
