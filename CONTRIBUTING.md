# 参与 DingDong 开发

欢迎提交问题、文档修正和小范围改动。提交前请确认改动可以按 [MIT](LICENSE) 许可发布。安全问题请参考 [SECURITY.md](SECURITY.md)。

## 从源码验证

在 macOS 14+ 上使用支持 Swift 5.9 或更高版本的 Xcode 工具链，进入项目根目录。

```bash
swift test
./build.sh
open dist/DingDong.app
```

常规测试使用模拟 CLI，不需要账号。可选的本机只读测试需已通过 ChatGPT 登录，并在今天或昨天有可读取的本地额度日志。

```bash
DINGDONG_LOCAL_TEST=1 swift test
```

不要把登录文件或真实消息放入测试夹具。报告问题时请注明平台、应用版本、CLI 版本、调度模式、时区和脱敏后的复现步骤。

## 代码入口

| 文件 | 职责 |
| --- | --- |
| [App.swift](Sources/DingDong/App.swift) | 窗口、菜单栏、定时检查、唤醒与偏好设置 |
| [Schedule.swift](Sources/Engine/Schedule.swift) | 额度模型、Harness 协议、时间判断与去重 |
| [Codex.swift](Sources/Engine/Codex.swift) | Codex 实时额度和日志快照 |
| [Antigravity.swift](Sources/Engine/Antigravity.swift) | agy 余额解析与独立发送 |
| [CLIProcess.swift](Sources/Engine/CLIProcess.swift) | 临时目录、子进程与超时处理 |
| [EngineTests.swift](Tests/EngineTests/EngineTests.swift) | 模拟 CLI、解析与调度回归测试 |
| [PackIcon.swift](Scripts/PackIcon.swift) | 将多种分辨率的 PNG 封装成 ICNS |

接入其他 harness 时，实现 `Harness` 的 `read`、`cached`、`send` 和 `name`，再从 `Monitor` 注入。当前调度策略按 Codex 的 5 小时窗口设计。其他窗口长度需要独立的调度策略和测试。

## 提交前

- 将功能修改和无关的格式改动分开。调度变更请覆盖时间边界、查询失败和重启后的行为。
- 更新中英文 README 中受影响的说明。不要把本机绝对路径、构建产物或用户设置提交到仓库。
- 运行 `./Scripts/package-source.sh` 生成带版本号的源码 ZIP 和 SHA-256 摘要。脚本只打包列出的公开文件，新增目录时请同步维护清单。
- CI 执行离线测试、应用构建和源码打包，不需要任何账号密钥，也不会自动发布版本。
