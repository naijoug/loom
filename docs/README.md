# Loom 文档

| 目录 | 内容 |
| --- | --- |
| [architecture/](architecture/README.md) | 当前技术架构：分层、`loomd` 协议、回合执行、数据存储、macOS 客户端、iOS 规划 |
| [plans/](plans/README.md) | 实施计划与验收记录，按日期 `plans/<YYYY-MM-DD>/<HH:MM>-<主题>.md` 存放，索引在 `plans/README.md` |
| [research/](research/) | 同类产品与源码调研 |

使用说明、构建与验收命令见仓库根目录的 [README](../README.md)。截图和设计草稿放在被忽略的 `.designs/`，不进入本目录。根目录的 `openwiki/` 是 OpenWiki 工作流生成的证据索引，不手工编辑。

## 写文档的约定

- 新的实施工作先在 `plans/<日期>/` 写计划，完成后回填结果与验证，并在 `plans/README.md` 登记。
- 架构变化（新模块、协议方法、表结构、进程关系）同步更新 `architecture/` 下对应页面。
- 引用源码用相对链接，指向 `src/` 下的实际路径。
