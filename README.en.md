<div align="center">
  <img src="Assets/AppIcon.png" width="124" alt="DingDong chick bell">
  <h1>DingDong</h1>
  <p><strong>Your quota refreshed. You hit snooze. The chicken is on it.</strong></p>
  <p><a href="README.md">简体中文</a> · English · <a href="LICENSE">MIT</a> · <a href="DISCLAIMER.md#english">Disclaimer</a></p>
</div>

![DingDong clocks in before sunrise](Assets/Morning.jpg)

At 7:05 the chicken sent a greeting. At 11:58 I woke up. When my boss asked who was online first, I had to give credit to the bird.

DingDong supports **Codex** and **Antigravity CLI** (experimental). Select one at a time. Pause scheduling before switching. Preferences, cooldowns and records are separate for each CLI.

For Codex, DingDong shows the remaining five-hour and weekly allowances and the reported reset time. Close the window and use the menu bar bell to bring it back. Each message runs in a separate ephemeral session, outside your projects.

> [!IMPORTANT]
> Automatic sending is off by default. You can check usage without turning it on. Sending uses the selected CLI account and consumes real quota. Only the service determines when a new usage window begins.

## Build and run

Use macOS 14 or later, Xcode Command Line Tools and either Codex CLI signed in with ChatGPT or an authenticated Antigravity CLI. Tested on Apple Silicon. The app interface is in Simplified Chinese.

From the extracted source directory, run:

```bash
./build.sh
open dist/DingDong.app
```

The app is ad hoc signed locally and has not been notarized. Quit older copies before updating. For launch at login, move the app to a stable location first.

## Models and replies

Pause scheduling to change the model and reasoning effort. The CLI decides when set to default. Codex choices come from the local model cache. Changing models resets effort to default. Some Antigravity models may reject individual effort levels.

DingDong reports known quota blocks, sign-in failures, throttling and connection problems. For the exact prompt “叮咚鸡”, the panel checks the final reply for “大狗叫”. This literal match cannot measure model quality. The preview stays in memory. History stores the outcome without raw replies or diagnostic logs.

Reopen the window from the Dock, Finder or the bell menu after closing or minimizing it.

## Choose a schedule

Wait for **实时查询** (live reading), enter a message of up to 120 characters and select a mode. **启用自动发送** enables the schedule. Turn it off before editing. **立即发送** attempts a real send even when scheduling is off.

| Mode | When it sends | If the live check fails |
| --- | --- | --- |
| 额度重置后 · After reset | When live five-hour usage is zero and no limit is reported. This may happen immediately on enable. | Waits for a live reading |
| 每日定时 · Daily | At 1–12 local times per day, unless a known limit blocks it | **Still attempts to send** |

Reset mode normally polls every five minutes. After a known reset time it can retry every minute. A send attempt, even a failed or manual one, starts a five-hour cooldown for reset mode. Daily mode checks for missed slots within roughly ten minutes of waking. DingDong does not wake the Mac. Quitting stops scheduling.

## Antigravity (experimental)

[Install agy](https://antigravity.google/docs/getting-started/?tab=cli), run `agy` to sign in, then check [agy usage](https://antigravity.google/docs/cli/commands/usage/). The desktop app alone may not include this tool. Common locations include `~/.local/bin/agy`, `/opt/homebrew/bin/agy` and `/usr/local/bin/agy`.

DingDong reads `agy usage --json` and displays each group's five-hour and weekly balances with local reset times when available. With multiple groups, select a specific model for reset mode. Only its matching group can trigger a send. Ambiguous matches pause reset-based sends. All groups share one schedule and cooldown.

Messages use `agy -p` with `--model` for explicit selections. Manual and daily sends also support the CLI default. Prompts may be visible in process arguments and the CLI may retain history.

![Employee of the month takes a well-earned keyboard nap](Assets/OffDuty.jpg)

## Codex data and accounts

DingDong uses the first executable found in the [CLI search list](README.md#找不到-codex-cli). It relies on Codex for authentication. If the live query fails, it scans recent local session log tails in `~/.codex/sessions` for a display-only snapshot. This may reflect a previous account.

Messages pass through standard input to `codex exec --ephemeral` in an empty temporary directory with a read-only sandbox. Requests still reach the provider. Preferences, message text, attempt timestamps and the last 12 status entries are stored locally in UserDefaults. Pause before switching accounts because schedules are shared.

Run `swift test` for offline tests. See the [contribution guide](CONTRIBUTING.md), [security policy](SECURITY.md) and [license](LICENSE). DingDong is independent of OpenAI and Google. Follow your provider's terms and do not use the app to circumvent service limits.
