<h1 align="center">You're absolutely the bottleneck!</h1>

<p align="center">
  <b>Fix your Claude desktop app.</b><br>
  Notifications you can see and hear, and a count of the sessions that need you.
</p>

<p align="center">
  <a href="media/demo.mp4"><img src="media/demo.webp" alt="Sessions finish or ask something, and their names show up in the Mac menu bar. F6 opens them one by one, and each long answer from Claude gets a yes."></a>
</p>

## Install

```bash
git clone https://github.com/Evgeny-/absolutely-the-bottleneck.git
cd absolutely-the-bottleneck
./build.sh
open ~/Applications/Bottleneck.app
```

You need macOS 14 or newer and Apple's Command Line Tools (`xcode-select --install`). A Claude update can break it, because it reads files that Claude doesn't document.

<details>
<summary><b>The part nobody reads</b></summary>

### What it fixes

I run a lot of Claude sessions at once, and the Mac app is bad at telling me when one of them needs me:

- When a session finishes, the notification has no banner and no sound. It's a known bug ([#106491](https://github.com/anthropics/claude-code/issues/106491)).
- The Dock icon doesn't count the finished sessions you haven't read yet ([#100738](https://github.com/anthropics/claude-code/issues/100738)).
- Nothing shows how much memory all those sessions and their dev servers take.

So mostly it was Claude waiting for me, not the other way round. This small menu bar app takes care of all three, and it doesn't change anything in the Claude app itself. It's called Bottleneck, after me.

### The icon

The little guy in the menu bar sleeps when nothing is going on, looks around while Claude works, and stares at you when Claude has a question.

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/moods-dark.png">
  <img src="media/moods-light.png" width="720" alt="Asleep: nothing is running. Looking around: Claude is working. Eyes wide open: Claude is waiting for you.">
</picture></p>

Orange is how many sessions are waiting for an answer. Blue is how many finished while you were doing something else. When that happens, you see the session's name in the menu bar for a few seconds and get a normal notification.

### The panel

Click the icon to see everything. The right side adds up the memory of Claude, its sessions and the dev servers they leave running. You can stop those servers from here.

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/panel-dark.png">
  <img src="media/panel-light.png" width="720" alt="The panel under the menu bar icon, with sessions on the left and limits, memory and dev servers on the right">
</picture></p>

### The key

One key opens the next session that needs you. It is off until you pick a key in the settings. Mine is F6.

### Archiving

There is a list of sessions that look done, because their PRs are merged or nobody touched them for a day. Tick the ones you don't need and hand the list to Claude to archive.

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="media/archive-dark.png">
  <img src="media/archive-light.png" width="480" alt="The window with sessions to archive">
</picture></p>

### Plan limits

To see your plan limits you also need a tiny Claude plugin, because Claude only gives those numbers to plugins. In the desktop app, click **+** next to the prompt, then **Plugins**, then **Add marketplace**, and enter `Evgeny-/absolutely-the-bottleneck`. The plugin is called `menu-bar-limits`. Everything else works without it.

### Good to know

- It never goes online. It only looks at Claude's files and the running programs on your Mac.
- It works with Claude 19.39161 on macOS 27.2.
- It sees sessions from the desktop app only, not from the terminal.
- If you mark a session as read here, Claude still shows its own blue dot.

### Changing it

It's plain Swift files and `build.sh`, no Xcode project. Run the app's binary with `--dump` to print what it sees. `media/make.sh` redraws the video and the screenshots. The projects in them are made up.

</details>

MIT license. Not made by or affiliated with Anthropic.
