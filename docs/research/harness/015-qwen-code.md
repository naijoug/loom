# Qwen Code

[QwenLM/qwen-code](https://github.com/QwenLM/qwen-code) @ [`f6db90d`](https://github.com/QwenLM/qwen-code/tree/f6db90d2ba0e6dfc12c80a14f0a6fbd63241bcaf)（2026-12-10）· 31.3k ★ · TypeScript · Apache-2.0

> **初查记录（2026-12-10）**　稀疏克隆未完成，按固定提交读取 README 与文件树（含 `docs/plans/` 文件名）。

## 定位

阿里通义的开源终端编码 Agent，与 Qwen 模型一起演进。早期源自 Gemini CLI，现在功能面已远超后者：Agent 团队、多模型竞技场、动态工作流、IM 渠道都内置。[README.md](https://github.com/QwenLM/qwen-code/blob/f6db90d2ba0e6dfc12c80a14f0a6fbd63241bcaf/README.md)

## 审批后继续原来的哪次调用

托管场景中，用户批准的是某一次工具调用的输入。同名工具可能一轮调用多次，钩子也可能重写参数。官方设计要求预览引用当前调用捕获的输入，变更后重新审批。

托管续接结构记录会话键、提示 ID、快照引用、运行时与工作区代次、批次、轮次、审批序号及动作 ID。命令步骤还可包含输入引用和配置版本。这里描述托管实现与设计，未核实每个客户端都呈现完整预览。

**Loom 验收建议**　同一批次连续发起两次同名操作，审批期间修改第二次参数再重连。旧卡只能对应旧输入，新的输入要单独确认。

文档与实现　[2026-10-05-hosted-approval-input-wiring.md L9](https://github.com/QwenLM/qwen-code/blob/f6db90d2ba0e6dfc12c80a14f0a6fbd63241bcaf/docs/design/2026-10-05-hosted-approval-input-wiring.md#L9) · [hosted-approval-continuation.ts L104](https://github.com/QwenLM/qwen-code/blob/f6db90d2ba0e6dfc12c80a14f0a6fbd63241bcaf/packages/cli/src/serve/hosted-approval-continuation.ts#L104) · [hosted-approval-selection.ts](https://github.com/QwenLM/qwen-code/blob/f6db90d2ba0e6dfc12c80a14f0a6fbd63241bcaf/packages/cli/src/serve/hosted-approval-selection.ts)

[检索该产品的文档](../sources.html#h15) · [官方入口](https://qwenlm.github.io/qwen-code-docs/zh) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | TypeScript |
| HU2 核心架构 | CLI + core；实验性 daemon `qwen serve` |
| HU3 模型层 | OpenAI、Anthropic、Gemini、Qwen 四种 API，第三方与本地（Ollama、vLLM），运行时切换 |
| HU4 工具执行与隔离 | 沙箱；审批模式 |
| HU5 会话存储 | ？ |
| HU6 前端形态 | TUI、IDE 插件、桌面、Web UI、IM 渠道 |
| HU7 对外接入 | `qwen -p`（headless）；TypeScript、Python、Java SDK；`qwen serve` 经 HTTP + SSE 提供 ACP（实验） |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1–HB3 | 文件、Shell、检索 | ✓ | — |
| HB4 | 权限与审批档位 | ✓ | 逐次确认、自动编辑等 |
| HB5 | 会话续接与历史 | ✓ | `/resume` |
| HB6 | 上下文压缩 | ✓ | 有自动压缩阈值重设计的计划文档 |
| HB7 | 多模型 | ✓ | — |
| HB8 | 项目指令文件 | ✓ | `QWEN.md`、`AGENTS.md` |
| HB9 | 非交互模式 | ✓ | — |
| HB10 | MCP 客户端 | ✓ | — |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA13 | **`/goal` + 独立验证者** | 会话持续工作，直到一个独立验证者接受结果；有 token 预算 | 可借鉴 |
| HA32 | **Agent Arena** | 同一任务在多个模型上跑，各自隔离的 git worktree，并排对比 | 可借鉴（低优先级） |
| HA31 | Agent 团队、动态工作流 | 领队与队员共享任务列表、互发消息（实验）；模型写 JS 工作流编排 Agent（并行扇出、验证） | — |
| HA01 | 子 Agent | 前台或后台运行 | — |
| HA14、HA17 | 自动记忆、自动技能 | `/learn` 把文档提炼成技能；内置 `/review`、`/batch`、`/bugfix` | — |
| HA35 | 定时任务 | `/loop` 与 cron 工具 | 不适用（当前） |
| HA16、HA06 | Hooks、LSP（实验） | — | — |
| HA08 | 电脑与浏览器 | 原生 MCP 工具（cua-driver） | 不适用 |
| HA02 | 计划模式 | 只读规划后再选审批模式 | — |
| HA22、HA33 | 沙箱、worktree | — | — |
| HA36 | IM 渠道 | Telegram、钉钉、微信、企业微信、飞书 | 不适用 |
| HA44 | 语音 | 语音输入；Qwen Live 实时语音（实验） | 不适用 |

## 值得参考的实现

- **目标由独立验证者判定完成**，而不是 Agent 自己说完成。Loom 若做「自动继续」，应采用这种外部判定加预算上限。

## 不宜照搬

- 实验功能很多，接口变动快；接入时优先用稳定的 headless 或 ACP。
