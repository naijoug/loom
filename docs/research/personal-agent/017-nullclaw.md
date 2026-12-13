# NullClaw

[nullclaw/nullclaw](https://github.com/nullclaw/nullclaw) @ [`5f1cade`](https://github.com/nullclaw/nullclaw/tree/5f1cade05c19b6ecdfb9565ae3305e892e484da9)（2026-12-10）· 8.3k ★ · Zig · MIT · 最近推送 2026-10-08

> **初查记录（2026-12-10）**　只读了 README。

## 定位

「最小的全自主 AI 助手基础设施」：678 KB 静态 Zig 二进制，峰值内存约 1 MB，Apple Silicon 上启动不到 2 ms，只依赖 libc。README 列出 50 多个 provider、19 个渠道、35 个以上工具、10 种记忆引擎、多层沙箱、隧道、硬件外设、MCP、子 Agent、流式和语音。配套的 nullhub 提供安装配置界面和编排观测。[README.md](https://github.com/nullclaw/nullclaw/blob/5f1cade05c19b6ecdfb9565ae3305e892e484da9/README.md)

## 多条记忆如何分配输入预算

每次问答只取少量相关记忆。加载器先取会话范围候选，空间仍有余量时再查全局内容。这样，同一关键词在当前任务和长期资料中出现时可以优先使用局部线索。

实现为两种范围各留 64 条候选上限，默认注入最多五条，以 4000 字节为总预算判断，并对单条正文做 UTF-8 截断和键去重。字节数和模型 token 数不能等量换算。

**Loom 验收建议**　用中文、表情、超长正文和两个范围重复的键测试。检查没有截坏字符，展示本轮实际引用条目，并允许用户排除全局记忆。

文档与实现　[README.md](https://github.com/nullclaw/nullclaw/blob/5f1cade05c19b6ecdfb9565ae3305e892e484da9/README.md) · [memory_loader.zig L14](https://github.com/nullclaw/nullclaw/blob/5f1cade05c19b6ecdfb9565ae3305e892e484da9/src/agent/memory_loader.zig#L14) · [memory_loader.zig L93](https://github.com/nullclaw/nullclaw/blob/5f1cade05c19b6ecdfb9565ae3305e892e484da9/src/agent/memory_loader.zig#L93)

[检索该产品的文档](../sources.html#p17) · [官方入口](https://nullclaw.github.io) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U2 常驻进程 | 单二进制 gateway；Docker Compose 默认端口 3210 |
| U3 Agent loop | 自研；provider、channel、tool、memory、tunnel、peripheral、observer、runtime 都是 vtable 接口 |
| U8 执行隔离 | landlock、firejail、bubblewrap、docker；配对、白名单、工作区范围、加密密钥 |
| 边缘部署 | Cloudflare Worker 示例：宿主 + WASM 策略逻辑 |

## 功能

B1–B4、B8 具备；技能、定时、会话未在 README 中看到。附加功能：A15 子 Agent、A18 沙箱、A25 语音、A27 硬件、A28 MCP、A36 隧道，A32 Web 控制台由 nullhub 部分提供。

## 对 Loom

参考价值低。可以记一笔的是 README 对配置安全的提醒：不要把 API key 写进 `CONFIG_ARGS`，命令行参数会出现在 shell 历史和进程列表里。Loom 调用 CLI 时应通过环境变量或文件传递凭据。

## 不宜照搬

- 以极致体积为卖点，功能广而浅；与 Loom 的产品方向无关。
