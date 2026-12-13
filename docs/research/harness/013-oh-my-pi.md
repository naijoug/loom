# oh-my-pi（omp）

[can1357/oh-my-pi](https://github.com/can1357/oh-my-pi) @ [`6db4edd`](https://github.com/can1357/oh-my-pi/tree/6db4edd21a3df136a0609e4f59028674f1f761f3)（2026-12-10）· 40.9k ★ · TypeScript + Rust（约 8 万行）· MIT

> **初查记录（2026-12-10）**　读取 README（约 740 行）。由 Stencil Labs 维护。

## 定位

pi 的「电池全配」分支：保留 pi 的会话与扩展模型，补上 pi 刻意不做的子 Agent、LSP、调试器、评审、记忆，并用 Rust 重写了大量工具。[README.md](https://github.com/can1357/oh-my-pi/blob/6db4edd21a3df136a0609e4f59028674f1f761f3/README.md)

## 从读文件到写补丁之间发生变化

Hashline 编辑要求模型基于最近读到的文件片段，携带文件快照标签和原始行号。省略的区域没有被模型读过。文件名正确也不表示模型手里的位置仍然有效。

Rust 应用层检查行号边界，对替换区间与邻近文本产生的歧义有专门的拒绝原因。紧凑提示描述的四位十六进制标签是编辑协议的一部分，不能拿来证明文件来源可信。

**Loom 验收建议**　用户在模型阅读后插入一行，或把目标段落复制两份。失败时显示目标已变化、重新读取和新差异，避免静默猜测应改哪一段。

文档与实现　[hashline-compact.md L10](https://github.com/can1357/oh-my-pi/blob/6db4edd21a3df136a0609e4f59028674f1f761f3/packages/coding-agent/src/edit/hashline-compact.md#L10) · [apply.rs L124](https://github.com/can1357/oh-my-pi/blob/6db4edd21a3df136a0609e4f59028674f1f761f3/crates/edit/src/modes/hashline/apply.rs#L124) · [apply.rs L362](https://github.com/can1357/oh-my-pi/blob/6db4edd21a3df136a0609e4f59028674f1f761f3/crates/edit/src/modes/hashline/apply.rs#L362)

[检索该产品的文档](../sources.html#h13) · [官方入口](https://omp.sh/docs) · [官网原始索引](https://omp.sh/llms.txt) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | TypeScript + Rust 原生模块；原生支持 Windows |
| HU2 核心架构 | 继承 pi |
| HU3 模型层 | 60+ provider；按角色或模型的**回退链**（429 或额度用尽时由下一个模型接完本回合）；按路径限定模型；同一 provider 多 key 轮换 |
| HU4 工具执行与隔离 | 交互模式有审批（「拿不准就问」） |
| HU5 会话存储 | 继承 pi 的 JSONL 会话树 |
| HU6 前端形态 | TUI；`/collab` 浏览器只读或读写链接 |
| HU7 对外接入 | 四个入口：交互、一次性、RPC（stdio）、ACP；另有 Node SDK |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。HB1–HB10 均具备（继承 pi 并补上审批）。

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA01、HA33 | **结构化子 Agent** | `task` 扇出到隔离 worktree，每个 worker 有自己的工具集，返回按 schema 校验的对象 | — |
| HA10 | Agent Hub | `Alt+A` 看全部子 Agent 的活动与用量，打开其实时记录、发引导消息、唤醒或终止 | 可借鉴 |
| HA23 | **Advisor 第二模型** | 另一个模型读每一回合，内联给出提示、担忧或阻断，独立上下文 | 可借鉴：与自动审核互补 |
| — | **流式规则（TTSR）** | 规则平时不进上下文；输出命中正则时中断流、注入规则、从同一点重试 | 可借鉴 |
| HA06 | LSP | 每次写文件都经 LSP | — |
| — | 调试器 | 驱动真实调试器 | — |
| — | Hashline 编辑 | 用内容哈希定位要改的行；文件已变时拒绝补丁 | — |
| HA34 | 评审 | 带优先级和结论 | — |
| HA14 | 记忆 | Agent 自己整理 | — |
| HA43 | `/collab` | 会话放到中继上，给链接和二维码，可只读观看或共同操控 | 不适用 |
| HA04 | 网页检索 | 25 个后端：代码托管、包仓库、论文、论坛、文档、漏洞库 | — |
| HA08 | 浏览器、桌面 | 驱动真实浏览器和桌面 | 不适用 |
| HA31 | `/vibe` | 以只读工具集指挥 `fast` / `good` 两个常驻 worker 会话 | — |
| — | `omp commit` | 拆成原子提交并校验提交信息 | — |
| HA27 | ACP | 可被编辑器驱动 | 可经通用 ACP 接入 |

## 值得参考的实现

- **回退链只接管当前回合**，冷却后恢复主模型。
- **子 Agent 返回结构化结果**，父 Agent 不必解析文字。

## 不宜照搬

- 功能面非常宽，部分（`/collab` 公网中继、桌面控制）与 Loom 的本机、保守定位不符。
