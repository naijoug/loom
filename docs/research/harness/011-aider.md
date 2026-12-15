# Aider

[Aider-AI/aider](https://github.com/Aider-AI/aider) @ [`5dc9490`](https://github.com/Aider-AI/aider/tree/5dc9490bb35f9729ef2c95d00a19ccd30c26339c)（2026-12-10 读取）· 50.4k ★ · Python · Apache-2.0

> **初查记录（2026-12-10）**　读取 README 与仓库内文档。**最近一次提交是 2026-05-22**，之后近 7 个月无提交，活跃度明显下降。

## 定位

终端里的 AI 结对编程，最早一批开源编码 Agent。以「仓库地图 + 编辑格式 + 自动 git 提交」著称，模型排行榜（编辑格式成功率）曾被广泛引用。[README.md](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/README.md)

## 功能全景与技术架构

**Git 项目 → 选择文件和聊天模式 → Coder 生成补丁 → 测试、提交与撤销**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 准备上下文 | 在仓库里选择可编辑文件，也可提供只读参考。仓库地图补充范围外的符号，减少把整个项目当作编辑目标的需要。 | [usage](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/website/docs/usage.md) · [repomap](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/website/docs/repomap.md) |
| 模式 | ask 用于询问而不直接改代码，code 直接编辑，architect 把解题和生成具体修改交给两个阶段，help 面向产品用法。 | [modes](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/website/docs/usage/modes.md) |
| 修改落地 | 根据模型与编辑格式选择 Coder。补丁要在本地解析和应用，无法定位的修改需要反馈给模型。大文件和含糊上下文会增加应用失败的机会。 | [usage](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/website/docs/usage.md) · [repomap](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/website/docs/repomap.md) |
| 验证 | 可配置 lint 与测试命令，修改后查看失败输出并再次修正。自动检查是否开启、覆盖了什么和最后一轮是否通过，应在任务记录里分开显示。 | [lint-test](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/website/docs/usage/lint-test.md) |
| 交付与脚本 | Git 集成便于检查 diff、跟踪自动提交和撤销。脚本可从命令行或 Python 发起，调用者要明确仓库状态、输入文件和提交策略。 | [git](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/website/docs/git.md) · [scripting](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/website/docs/scripting.md) |

### 运行路径与状态归属

BaseCoder 组织消息、生成和编辑，模型配置决定请求参数。RepoMap 对符号关系排序，ChatSummary 处理长历史，GitRepo 负责仓库修改与提交。撤销的对象取决于版本历史，和任意目录的文件快照能力不同。

**源码入口**　[主循环](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/coders/base_coder.py) · [Git操作](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/repo.py) · [仓库地图](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/repomap.py) · [交互命令](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/commands.py) · [模型配置](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/models.py) · [历史摘要](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/history.py)

## 仓库地图如何塞进有限上下文

用户只把少数文件加入对话，模型仍需要知道其他模块在哪里定义、如何被调用。仓库地图给出相关符号和局部结构，减少把整库正文放入提示的需要。

实现缓存语法标签，按定义和引用关系排序，优先补入特殊文件。生成树形文本后在 token 预算内搜索能放入的条目数量。渲染上下文缓存会比较文件修改时间。

**Loom 验收建议**　让两个项目含有同名符号，修改其中一个定义后重新提问。界面应区分自动加入的结构摘要和用户明确提供的文件，并能解释摘要为何变化。

文档与实现　[repomap.md](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/website/docs/repomap.md) · [repomap.py L49](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/repomap.py#L49) · [repomap.py L658](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/repomap.py#L658)

[检索该产品的文档](../sources.html#h11) · [官方入口](https://aider.chat/docs) · [官网原始索引](https://aider.chat/sitemap.xml) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | Python；pip / uv |
| HU2 核心架构 | 单进程对话循环；每种编辑格式一个 coder |
| HU3 模型层 | LiteLLM，云端与本地模型 |
| HU4 工具执行与隔离 | 没有通用工具调用；模型输出编辑块，由 Aider 应用；命令执行需确认 |
| HU5 会话存储 | 聊天历史 Markdown 文件 |
| HU6 前端形态 | 终端；可选浏览器界面 |
| HU7 对外接入 | 命令行参数（`--message`）；非正式的 Python 用法 |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1 | 文件读写与编辑 | ✓ | 多种编辑格式（diff、whole、udiff 等） |
| HB2 | Shell 执行 | 部分 | `/run`、lint 与测试命令 |
| HB3 | 代码检索 | 部分 | 靠仓库地图，不是工具检索 |
| HB4 | 权限与审批档位 | 部分 | 只有确认提示 |
| HB5 | 会话续接与历史 | 部分 | 恢复聊天历史 |
| HB6 | 上下文压缩 | 部分 | 历史摘要 |
| HB7 | 多模型 | ✓ | — |
| HB8 | 项目指令文件 | 部分 | conventions 文件需手动加入 |
| HB9 | 非交互模式 | ✓ | `--message` |
| HB10 | MCP 客户端 | ✗ | 文档未见 |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA07 | **仓库地图** | 用 tree-sitter 提取符号，按图排序选出相关部分放进上下文 | 可借鉴：Research 的上下文选择 |
| — | 自动提交 | 每次编辑自动 git commit，`/undo` 撤销上一次提交 | — |
| HA40 | architect / editor | 一个模型出方案，另一个模型写编辑 | — |
| HA42 | watch 模式 | 在 IDE 里写特定注释触发 Aider | — |
| HA05、HA04 | 图片与网页 | 加图片、抓网页 | — |
| HA44 | 语音 | 语音转代码 | — |
| — | lint 与测试循环 | 编辑后自动跑 lint、测试并修复 | 可借鉴 |
| — | 复制到网页聊天 | 和网页版 LLM 来回粘贴 | — |

## 值得参考的实现

- **仓库地图**：不依赖工具调用就能给模型「整个仓库的轮廓」，对只读 Research 的上下文准备有参考价值。

## 不宜照搬

- 自动提交会改写用户的 git 历史，Loom 不应默认这样做。
- 维护放缓，不建议作为 Loom 的新接入对象。
