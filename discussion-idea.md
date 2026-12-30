# 扩展主题配色能力：Markdown 强调色、语法默认色与用户提示面板（附 OC 风格示例主题）

> 已发布：<https://github.com/ccch1mneyyy/dsh-TUI/discussions/2331>

## 背景与场景

目前在 `~/.dsh-tui/themes/` 写自定义主题，或通过插件提供主题时，只能调整 `Theme` 已有的颜色键。希望让终端整体配色风格统一时，仍有一些展示色无法配置：

- **Markdown**：标题固定为 H1 `accent`、H2 `permission`、H3/H4 正文、H5/H6 `subtle` 的阶梯；加粗和斜体继承正文色；列表标记固定用 `permission`。
- **代码高亮**：未分类的普通 token 固定回退到 `syntaxVariable`，无法单独设置默认 token 颜色。
- **用户提示与输入前缀**：用户提示是单行加粗 `userPromptLabel`、无底色；输入框的 `❯ ` 前缀在低于最高思考强度档时用默认/压暗色，最高档使用点火色。

比如想配一套 OC 风格的深/浅色主题时，只能改 `accent` 等全局色，Markdown 标题与强调色、用户提示面板和 `❯` 前缀无法跟随主题自己的蓝色/暖色体系。

## 期望行为

建议给主题契约增加 7 个可覆盖的配色槽位；内置主题不设置时保持现有观感完全不变：

- `syntaxDefault`：代码中默认/未分类 token 的颜色；留空时回退到 `syntaxVariable`。
- `markdownHeading` / `markdownStrong` / `markdownEmphasis` / `markdownListMarker`：覆盖 Markdown 标题、加粗、斜体与列表标记颜色；留空时保持现有的按级标题阶梯、正文继承色和 `permission` 列表标记。
- `userPromptBackground`：非空时，历史中的用户提示与滚动置顶提示头渲染为三行面板（上下留白，仅左侧 `promptBorder` 边框，正文使用 `text` 颜色）；留空时保持现有加粗 `userPromptLabel` 样式。
- `promptGlyph`：给提示前缀 `❯ ` 单独着色：输入框低于最高思考档时使用该色（最高档仍用 `ignition`）；启用 `userPromptBackground` 时，用户提示与置顶提示头的前缀也使用该色。留空保持原有默认/压暗或 `userPromptLabel` 着色。

新键可同时用于静态 JSON 主题、`tuiThemes` 运行时主题和内置主题未来可能的配色；未设置时渲染路径与当前版本一致。

## 为什么应由 dsh-TUI 解决

这些颜色作用于内置 Markdown 渲染器、用户提示组件和 `EffortChargeGlyph`。外部插件通过 `tuiThemes` 只能覆盖 `Theme` 已暴露的键，无法给这些组件注入新的语义色；因此需要由 dsh-TUI 扩展主题契约与对应渲染逻辑，而不是让插件绕过主题系统或直接改写用户主题目录。

## 相关已有讨论

搜索了仓库现有 Discussions 和 issues，没有发现重复提案；以下议题与本提案相邻但范围不同：

- [#1855](https://github.com/ccch1mneyyy/dsh-TUI/discussions/1855) 讨论“把 theme 作为唯一颜色入口”并让底栏提示与助手正文颜色可配（对应实现见 #1853 / #1854）。本提案不调整主题/品牌入口，只补齐 Markdown 强调色、语法默认色、用户提示面板与提示前缀这几类尚未暴露的展示色。
- [#594](https://github.com/ccch1mneyyy/dsh-TUI/discussions/594) 提议按 permission 模式给输入框外框不同颜色提示；本提案的 `promptBorder` / `promptGlyph` 属于主题自身配色，不改变 permission 模式语义。
- [#2176](https://github.com/ccch1mneyyy/dsh-TUI/issues/2176) 讨论外部修改自定义主题文件后的热重载；本提案不涉及主题文件缓存或重新加载机制。

## 影响范围与兼容性

- 面向使用自定义静态主题或插件主题的用户；不设置新键时行为完全不变。
- 不新增依赖、命令、环境变量或持久化格式；旧主题 JSON 继续正常加载。
- 不改变自动明暗检测、主题选择器排序、`/theme` 持久化、16/256/truecolor 回退与现有快捷键。
- `Theme` 类型增加 7 个字段并补充文档；主题选择器实时预览会自然使用新色板。

## 验证方式（验收条件）

- 主题契约与加载：内置主题键集合完整且新键默认空值；自定义 JSON / 插件主题接受新键；非法颜色仍逐键跳过并告警。
- 渲染行为：Markdown 标题/强调/列表、代码默认 token、用户提示面板、置顶提示头与 `❯` 前缀在深/浅主题下颜色正确；内置旧主题输出不变。
- 现有主题、Markdown、热切换与预览相关回归全部通过，并在真实终端检查一组深/浅色主题。

## 示例主题

如果通用能力获认可，计划同时向 `docs/examples/themes/` 补充两套 OC 风格静态示例主题（不是内置主题）：

- `oc-dark.json` / `oc-light.json`，复制到 `~/.dsh-tui/themes/` 后即可在 `/theme` 中选择；
- 两套主题的 `promptBorder` 与 `promptGlyph` 使用统一蓝色（深色 `#7699FE`，浅色 `#6C8FFE`），用户提示面板背景分别为 `#141414` / `#F2F2F2`；
- 同时展示 Markdown 强调色与 `syntaxDefault` 配置，不改变现有内置主题家族。

想请维护者确认：

1. 通用主题配色能力是否符合项目范围和方向？
2. 如果认可，示例主题放在 `docs/examples/themes/` 并随主题文档提供是否合适？还是更希望采用其他位置、命名或文档形式？
