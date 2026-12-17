# My Multi-Agent Setup for Linux

Launch Claude Code and Codex in Warp from one project picker. Choose the account you need, see which profiles are open, and carry a task across accounts with a shared project checkpoint.

This is the Linux/Warp port of [Ashkan’s My Multi-Agent Setup](https://github.com/ashkanRmk/my-multi-agent-setup).

![Session Composer showing projects, account choices, and an open Claude Work session](docs/screenshots/linux-composer.png)

## Install

You need Warp Stable, Python 3.11+, uv, Bash, xdg-utils, and at least one supported agent CLI. Claude Code also needs jq.

```bash
git clone --branch feat/linux-warp-support https://github.com/alisalmeh/my-multi-agent-setup.git && ./my-multi-agent-setup/install-linux.sh
```

The default install expects both CLIs. If you only use Codex, run
`./install-linux.sh --account codex-personal --account codex-work` from the checkout.
See the [Linux setup guide](warp/INSTALL.md) for existing profile folders and sign-in.

## Start a session

1. Open a terminal in Warp and run `session-composer`, or open **Session Composer** from your Linux applications menu.
2. Click **Browse** and choose your project folder. Use the **★** to keep it in Favorites.
3. Pick one account. Add a task if you have one, then click **Open in Warp**.

Composer remembers the last project. Open it again and pick another account whenever you need one. The sidebar counts open profiles, and the account cards show which local Claude and Codex sessions are running in Warp for the selected project.

| Shortcut | Action |
| --- | --- |
| **Ctrl+O** / **Ctrl+F** | Browse folders / search projects |
| **Ctrl+1** / **Ctrl+2** | Claude Personal / Claude Work |
| **Ctrl+3** / **Ctrl+4** | Codex Personal / Codex Work |
| **Ctrl+Enter** | Open the selected account in Warp |

Each profile signs in once and keeps its own settings, conversations, and quota. Select **Multi-Agent Indigo** in Warp’s theme picker. In each Codex profile, use **/statusline → Choose a status line provider → Multi-Agent Indigo** to enable its HUD.

## Continue on another account

1. Ask the current agent to save its progress and next step in `.session-composer/handoff.md`. Composer includes checkpoint instructions in the sessions it launches.
2. Reopen Composer on the same project, choose the next account, and leave the prompt blank.
3. Click **Open in Warp**. The next agent reads the saved checkpoint and uses its own quota.

From the project directory, you can also switch with `session-composer start codex-personal` or `session-composer start codex-work`. Use one agent at a time for the same task so their checkpoints stay consistent.

## Work side by side

Open the second account from Composer, then drag its pane header into the first account’s tab and drop it to the side. The current conversation stays open. You can also use Composer’s **Copy split command** in a terminal pane you split yourself. [Warp split panes](https://docs.warp.dev/terminal/windows/split-panes/)

## Update or uninstall

From the checkout, rerun `./install-linux.sh` to update with the same account options. Preview removal with `./uninstall-linux.sh --dry-run`, then run `./uninstall-linux.sh` to remove the recorded integration files. Account data, project files, and handoff notes stay in place.

See the [Linux setup guide](warp/INSTALL.md) for optional layouts, custom profile folders, and Warp Preview.

[MIT license](LICENSE)
