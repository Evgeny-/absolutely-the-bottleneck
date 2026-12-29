# You're absolutely the bottleneck!

Your agents are done. They are waiting for you, and you are in another tab.

**Bottleneck** is a small Mac menu bar app for the Claude desktop app. It shows which coding sessions wait for you, which ones have finished, and how much memory they all take.

[![Bottleneck in the menu bar: a session finishes, another one asks a question, and the panel shows them all](media/demo.webp)](media/demo.mp4)

## What it does

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/moods-dark.png">
  <img src="media/moods-light.png" width="720" alt="The creature sleeps when all is quiet, looks around while Claude is working, and stares when Claude waits for you">
</picture>

- **Counts what needs you.** Orange is for sessions that wait for your answer, blue for finished ones you haven't read.
- **Says who it was.** When a session finishes or asks something, its name slides into the menu bar for three seconds. You also get a notification, unless you are already in Claude.
- **Takes you there.** One key opens the next session that needs you. Pick any key in Settings, even a bare F6.
- **Shows the whole picture.** Click the icon for every session, your plan limits, memory and local servers, with a button to stop a server you forgot.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/panel-dark.png">
  <img src="media/panel-light.png" width="656" alt="The panel: sessions on the left, plan limits, memory and local servers on the right">
</picture>

- **Helps you clean up.** It finds sessions that look done, for example because their PRs are merged, and hands the list to Claude to archive.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/archive-dark.png">
  <img src="media/archive-light.png" width="576" alt="The archive window: sessions that look done, with their PRs and memory">
</picture>

## Install

You need macOS 14 or later, the Claude desktop app, and Apple's Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/Evgeny-/absolutely-the-bottleneck.git
cd absolutely-the-bottleneck
./build.sh
open ~/Applications/Bottleneck.app
```

### Plan limits

Claude tells the limits only to its own plugins, so the app needs a tiny one to show them. It saves the percentages and reset times to `~/.claude/menu-bar-limits.json` after each answer.

In the Claude desktop app, click **+** next to the prompt, then **Plugins** and **Add marketplace**. Enter `Evgeny-/absolutely-the-bottleneck` and add `menu-bar-limits`.

Without the plugin everything else works, and the limits stay hidden.

## Good to know

- **Your data stays on your Mac.** The app reads files that Claude keeps there and the list of running processes. It never connects to the internet.
- **A Claude update can break it.** Those files are not documented and can change. Bottleneck was made with Claude 19.39161 on macOS 27.2.
- **Terminal sessions don't show up.** Only sessions from the Claude desktop app do.
- **Local servers** are programs that listen on a port and run from a Git repository in your home folder.
- **Mark as read** works only in Bottleneck. Claude keeps its own blue dot until you open the session.

## Development

There is no Xcode project, only Swift files and `build.sh`.

| Command | What it does |
|---|---|
| `./build.sh` | Builds the app and installs it in `~/Applications` |
| `~/Applications/Bottleneck.app/Contents/MacOS/bottleneck --dump` | Prints what the app sees |
| `media/make.sh` | Draws the pictures and the video above, with made-up projects |

## License

[MIT](LICENSE). Not affiliated with Anthropic. Claude is a trademark of Anthropic.
