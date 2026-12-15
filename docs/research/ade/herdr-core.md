# Herdr Core

给人和 Agent 共用的持久终端服务。可以离开再接管，也可以让父任务管理一组子程序。

[固定版本 81a2cb6](https://github.com/herdrdev/herdr-core/tree/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543) · [使用说明](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/README.md) · [全部产品](../README.md)

## 功能全景与技术架构

**命令行或自建客户端 → core → holder → PTY 与程序**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 启动与观察 | 前台运行流式等待结果，后台运行返回终端地址。列出活动终端、只读查看尾部、附着接管和脱离查看各有独立操作。等待超时并不终止程序。 | [项目说明](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/README.md) · [commands](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/docs/commands.md) |
| 模板与委派 | 模板定义命令和角色。父终端可启动子 Agent、发消息并等待回报。默认子任务跟随父任务，也可显式允许独立存活。模板本身不安装 CLI。 | [templates](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/docs/templates.md) · [项目说明](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/README.md) |
| 协作避让 | 发送与父任务提醒会等待用户已有的草稿，安静时间与草稿占用有不同配置。程序通过 OSC 报告状态，未上报时宿主不应自行猜测审批结果。 | [项目说明](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/README.md) · [commands](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/docs/commands.md) |
| 跨机器 | 用 SSH 主机定义接入其他机器，选定目标后命令在对应机器的运行环境中处理。模板、程序安装和当前环境都要按机器核对。 | [machines](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/docs/machines.md) · [security](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/docs/security.md) |
| 恢复 | 控制服务重启时可以利用 holder 留存的尾部重建屏幕。程序已丢失时，keep 允许重新开 shell，原有画面可作为历史显示，命令不会自动重跑。 | [项目说明](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/README.md) |

### 运行路径与状态归属

客户端发送寻址和控制命令，core 路由终端、模板、主机和状态。独立 holder 持有 PTY 并持续抽取输出，程序状态按终端保存。这里核的是公开 herdr-core，商业 App 的额外界面与云端能力未用核心源码代证。

**源码入口**　[核心服务](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/server.rs) · [PTY持有](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/holder.rs) · [状态记录](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/status.rs) · [运行管理](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/runtime.rs) · [模板解析](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/templates.rs) · [主机寻址](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/machines.rs) · [客户端](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/client.rs)

[按主题查阅资料](../sources.html#x01) · [本机发现专题](../local-agent-discovery.md)

## Herdr 的终端接续与程序丢失

用户可以后台启动程序、只读查看末尾输出或附着接管。离开查看器不结束程序。使用 keep 的终端在原程序丢失后恢复到新 shell，旧任务不会自动重跑。

herdr-core 的 holder 是程序父进程，持续读取 PTY，按终端保留约 1 MB 尾部供 core 重建画面。程序状态来自 OSC 7501 上报，文档还允许把旧屏幕放在新 shell 上方。旧屏幕中的成功提示不能证明当前进程完成。

**Loom 验收建议**　分别关闭查看器、重启控制服务和终止被托管的程序。界面要区分重新附着、仅有历史和需要重新启动，并明确标记历史分隔线。
