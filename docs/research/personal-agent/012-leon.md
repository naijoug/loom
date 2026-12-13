# Leon

[leon-ai/leon](https://github.com/leon-ai/leon) @ [`c866310`](https://github.com/leon-ai/leon/tree/c86631087824368de2c88ce16620630a28bb11be)（2026-12-10）· 17.8k ★ · TypeScript（Node 24）· MIT

> **初查记录（2026-12-10）**　只读了 README；`core/context/ARCHITECTURE.md` 未读。

## 定位

2017 年开始、2019 年开源的个人助手，现在为 2.0 重写成 Agent 形态，还没有正式发布（「It is not ready yet」）。作者强调自己写 Agent loop，不套别人的：持续的 Agent 循环、在隔离 worker 中执行工具、渐进式上下文管理、多层记忆。桌面端计划在 2.0 alpha 提供，目前是 Web 预览。[README.md](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/README.md)

## 常驻助手如何刷新设备上下文

Leon 的受控模式执行已定义的技能和动作，Agent 模式可以持续选择工具。架构文档把用户工作区的说明和资源引用与会话历史分开，解除工作区归属不代表删除引用源。

上下文文件有各自的有效期，管理器区分开机后台更新、周期更新和读取触发的更新。这样系统信息和长期资料可以采用不同频率。README 提醒旧版官网指南对应上一代，此处取仓库内的 2.0 设计。

**Loom 验收建议**　设备信息已过期且刷新超时时保留最后一次成功时间。切换项目时检查上一项目的资料不会被当成当前上下文。

文档与实现　[ARCHITECTURE.md L5](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/core/context/ARCHITECTURE.md#L5) · [context-file.ts L1](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/context-manager/context-file.ts#L1) · [context-manager.ts L60](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/context-manager/context-manager.ts#L60)

[检索该产品的文档](../sources.html#p12) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | 新 Web App（`localhost:5366/web-app/`）；桌面端规划中 |
| U3 Agent loop | 自研持续循环；独立的工具调用可在隔离 worker 中并发 |
| U7 存储与记忆 | 临时上下文、持久事实与偏好、每日摘要、近期讨论记忆，按 profile 隔离；需要时可回查原始对话 |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B4、B5 | ✓ | 工具声明自己的函数、设置、依赖和二进制，准备好后可复用；「原生技能」按显式动作执行，「Agent 技能」引导循环处理灵活任务，两者共用工具系统 | 参考 |
| A04 | 部分 | 按需检索相关记录 | — |
| A18 | 部分 | 工具在隔离 worker 中运行 | — |
| — | 生成式 UI（Aurora 组件库） | 在对话中渲染交互图表、表单 | 参考 |
| — | 大输出存为产物 | 工具大输出放进 artifacts，不占工作上下文；旧对话按需压缩 | 可借鉴 |
| — | Vibes | 按季节、时间、天气变化的界面氛围 | 不适用 |

## 值得参考的实现

- **大输出转产物**：与 T3 Code「超过 32 KiB 的粘贴变附件」同一思路。Loom 的工具活动面板可以把超长输出折叠为文件引用。
- **结构化回答组件**：Loom Research 报告目前是 Markdown，可以考虑为表格和图表提供原生组件。

## 不宜照搬

- 2.0 尚未发布，接口变化频繁，暂时不宜作为实现参考。
