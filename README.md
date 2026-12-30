<div align="center">
  <img src="Assets/AppIcon.png" width="124" alt="DingDong 的小鸡铃铛图标">
  <h1>DingDong</h1>
  <p><strong>5h 额度刷新了，人还没刷新。没招了，养只鸡吧。</strong></p>
  <p>
    <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-24292F?logo=apple">
    <img alt="SwiftUI" src="https://img.shields.io/badge/SwiftUI-native-F05138?logo=swift&logoColor=white">
    <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/license-MIT-5954D8"></a>
  </p>
  <p>简体中文 · <a href="README.en.md">English</a> · <a href="#快速开始">快速开始</a> · <a href="DISCLAIMER.md">免责声明</a></p>
</div>

![天还没亮，叮咚鸡已经开始替你敲回车](Assets/Morning.jpg)

> **07:00**　闹钟响了。我按了「再睡 5 分钟」。<br>
> **07:05**　叮咚鸡醒了，给 AI 发了一句「叮咚鸡」。<br>
> **11:58**　我醒了。<br>
> **12:00**　老板问今天谁最早上线。我看了看键盘，没敢邀功。

以前总觉得 5 小时额度用不完，是自己不够努力。后来发现，我和额度上的根本不是同一个班。

**DingDong** 是一款 macOS 菜单栏小工具。你可以只看余额，也可以让它在每天指定时间，或检测到 5 小时额度恢复时，向 **Codex** 或 **Antigravity** 发一条短消息。每次都从空目录开始，不需要打开项目。

> [!IMPORTANT]
> 自动发送默认关闭。只查看额度无需开启它。发送会使用所选 CLI 当前登录的账号并消耗真实额度。服务端决定如何计量和重置，DingDong 不保证一条消息就能启动新的计时窗口。

## 快速开始

需要 macOS 14 或更高版本、Xcode 命令行工具，以及下表中至少一种已登录的 CLI。当前在 Apple Silicon 上验证过。界面语言为简体中文。

| 服务 | 准备工作 | 支持情况 |
| --- | --- | --- |
| Codex | 使用 ChatGPT 账号登录 Codex CLI | 实时余额、重置时间、本地快照、手动和计划发送 |
| Antigravity（实验性） | [安装 Google Antigravity CLI](https://antigravity.google/docs/getting-started/?tab=cli)，在终端运行 `agy` 登录 | 分组额度、模型选择、手动和计划发送 |

在下载并解压的源码目录中运行以下命令。

```bash
./build.sh
open dist/DingDong.app
```

首次构建会编译 Swift 代码、生成多尺寸图标并在本机签名。项目没有第三方 Swift 包依赖。当前构建使用临时签名，未做 Apple 公证。升级前请先退出旧版。

1. **选择服务**　在顶部选择 Codex 或 Antigravity。每次只运行一个服务，先暂停自动发送再切换。两边的消息、计划、去重时间和记录分别保存。
2. **选择模式**　输入最多 120 个字符的短消息，例如「叮咚鸡」。需要修改配置时先关闭自动发送。
3. **启用计划**　打开「启用自动发送」。如需登录时启动，请先将应用移到固定位置，例如「应用程序」文件夹。

「立即发送」独立于自动开关，点击即尝试发送。选择「退出 DingDong」会停止后台调度。

## 模型、强度与回复

先暂停自动发送，选择模型和推理强度。选「默认」时交给对应 CLI 决定。Codex 从本机 `~/.codex/models_cache.json` 读取可见模型和强度列表。Antigravity 使用额度组中的模型及 CLI 支持的强度选项，具体模型可能只接受其中一部分。切换模型时强度恢复默认。

- **额度不足**　实时查询确认当前额度不可用时，手动发送会直接提示原因，定时任务记录跳过。限流、登录过期、连接失败和参数不兼容会分别提示。未识别的进程错误显示退出码。
- **叮咚鸡**　当消息为「叮咚鸡」时，应用检查最终回复是否包含「大狗叫」。这只是字面匹配，不能证明模型身份或推理水平。回复预览只在内存中显示，历史仅保存结果摘要，不保存原始错误日志。
- **重新打开**　关窗后，点 Dock 图标、在访达再次打开应用或选择菜单栏铃铛中的「打开 DingDong」。也可在应用前台按 ⌘,。

## 两种模式

| | 额度重置后 | 每日定时 |
| --- | --- | --- |
| 触发条件 | 实时查询显示 5 小时用量为零，且未检测到额度限制 | 按 Mac 本地时间，每天 1–12 个时间点 |
| 首次开启 | 当前为满额时可能立即发送 | 从启用后的下一个时间点开始 |
| 查询失败 | 等待下一次实时查询 | **仍会尝试发送** |
| 防重复 | 上次发送尝试后至少间隔 5 小时 | 每个时间点最多尝试一次，自动发送至少间隔 60 秒 |
| 睡眠唤醒 | 重新查询，已有用量则等待下轮 | 只考虑最近约 10 分钟内的计划 |

自动模式通常每 5 分钟查询一次。已知重置时刻到达后，如果仍在等待确认，约每分钟复查一次。发送失败和手动发送也会记入上次尝试时间。Mac 睡眠期间不会被 DingDong 唤醒。

## 接入 Antigravity

桌面版与命令行工具分开检测。安装后在终端运行 `agy usage`，确认能看到账号额度，再回到 DingDong 点击刷新。默认查找 `~/.local/bin/agy`、`/opt/homebrew/bin/agy`、`/usr/local/bin/agy` 等位置。若已安装至其他目录，可将可信的 `agy` 链接到上述位置。

- **查询**　通过 [agy usage --json](https://antigravity.google/docs/cli/commands/usage/) 读取各组的 5 小时与每周剩余比例。重置时间按 Mac 本地时区显示，服务未提供时留空。
- **选择模型**　多组额度时，在「发送模型」选择具体模型，再开启「额度重置后」。只根据对应组触发。模型列表从 CLI 的分组说明中读取。无法唯一匹配时暂停按额度触发。
- **发送**　通过 [非交互模式](https://antigravity.google/docs/cli/reference/) 调用 `agy -p`，选定模型时同时传入 `--model`。使用默认模型时仍可手动或定时发送。不同模型组共用 Antigravity 的计划和防重复计时。

## 账号与隐私

- **登录**　通过所选 CLI 使用已有登录状态。DingDong 不提供密码输入框，也不直接读取认证文件。切换账号前建议先暂停计划，当前版本没有按账号隔离设置和发送记录。
- **Codex 查询**　优先调用 `account/rateLimits/read`。失败时尝试从 `~/.codex/sessions` 中今天和昨天的会话日志末尾提取额度快照。快照只用于显示。
- **Codex 发送**　在空临时目录运行 `codex exec --ephemeral`，使用只读沙箱，消息通过标准输入交给 CLI。临时会话仍会将请求发送给服务提供方。
- **Antigravity 发送**　消息作为单个命令行参数传入，可能出现在本机进程列表中。CLI 可能保留会话记录。请只填写普通问候语。
- **存储**　配置、消息正文、去重时间与最近 12 条状态保存在本机 UserDefaults。请勿在消息中填写凭证或机密内容。

<details>
<summary><strong>常见问题与排查</strong></summary>

### 找不到 Codex CLI？

依次检查以下可执行文件。应用使用首个可执行的路径，暂不自动搜索其他位置。

```text
/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex
/Applications/Codex.app/Contents/Resources/codex
/opt/homebrew/bin/codex
/usr/local/bin/codex
```

### 只能看到「本地快照」？

检查网络、CLI 版本和 ChatGPT 登录状态。用上面实际命中的 CLI 执行 `login status`。本地快照可能过期，也可能来自切换前的账号。

### 发送成功却没有历史会话？

Codex 使用临时会话，Antigravity 的历史记录由其 CLI 管理。「已收到回复」表示应用读到了非空的最终回复。请刷新额度查看服务端结果，避免反复点击发送。

### 双击后看不到窗口？

点菜单栏铃铛，选择「打开 DingDong」。如果刚从旧版升级，请彻底退出已有进程，再打开新版本。

</details>

![程序员终于起床，获得最佳员工奖的叮咚鸡在键盘上补觉](Assets/OffDuty.jpg)

<p align="center"><em>本月全勤奖得主。奖品是半勺小米和一张机械键盘床。</em></p>

## 参与开发

运行 `swift test` 执行离线测试。查看 [贡献指南](CONTRIBUTING.md) 了解项目结构、模拟 CLI、构建和打包方法。报告安全问题前请阅读 [安全说明](SECURITY.md)。

## 免责声明与许可

DingDong 是独立项目，与 OpenAI 和 Google 均无隶属关系。请遵守适用于账号的服务条款及组织规定，勿用于规避使用限制。启用前请阅读 [完整免责声明](DISCLAIMER.md)。

项目采用 [MIT 许可证](LICENSE)。分发代码或其重要部分时请保留版权及许可声明。
