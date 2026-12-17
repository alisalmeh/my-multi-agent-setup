# My Multi-Agent Setup for Linux

Run **Claude Code and Codex side by side in [Warp](https://www.warp.dev/)**.
Keep Personal and Work accounts separate, start sessions from **Session Composer**,
and see your model, context and usage in the terminal.

Linux port of [Ashkan’s My Multi-Agent Setup](https://github.com/ashkanRmk/my-multi-agent-setup).

## Quick start

Install Warp Stable, Python 3.11+, uv, Bash and xdg-utils. The default setup uses both
Claude Code and Codex. Claude profiles also need jq. If you use one provider, select
its profiles in [Personal and Work accounts](#personal-and-work-accounts).

```bash
./install-linux.sh
```

Open **Session Composer** from your application menu. Pick a project, account, model
and effort, then press **Ctrl+Enter**. Warp opens a tab in that project’s folder.

Select **Multi-Agent Indigo** in Warp’s theme picker. For the Codex HUD, choose
**Multi-Agent Indigo** from `/statusline`.

<p align="center">
  <img src="docs/screenshots/linux-composer.png" alt="Linux Session Composer with a project and prompt ready to launch" width="56%" align="middle">
  <img src="docs/screenshots/linux-composer-accounts.png" alt="Linux account picker with Personal on the left and Work on the right" width="41%" align="middle">
</p>

## Switch accounts mid-project

1. Pick your project folder in **Session Composer**, select **Claude Work**
   with **Ctrl+2**, and start your task.
2. To switch, reopen Composer with the same folder, select **Codex Personal**
   with **Ctrl+3**, leave the prompt blank, and press **Ctrl+Enter**.

Both agents use the same working files and `.session-composer/handoff.md`.
Composer asks each agent to read the note and update it at checkpoints.
It creates a local `.gitignore` alongside the note. Run one agent at a time
on the same task so their checkpoints stay consistent.
The new session uses the selected account's model and usage quota. It picks up
from the last saved checkpoint. Provider chats stay in their own profiles.
For work already started in a regular CLI session, ask that agent once to write
its current progress and next step to the handoff file.

## Keyboard shortcuts

These keys work inside **Session Composer**.

| Keys | Action |
|---|---|
| Ctrl+Enter | Start the session in Warp |
| Ctrl+1 / Ctrl+2 | Select Claude Personal / Claude Work |
| Ctrl+3 / Ctrl+4 | Select Codex Personal / Codex Work |
| Ctrl+O / Ctrl+F | Browse folders / search projects |
| Ctrl+Shift+A | Open the account picker |
| Ctrl+Shift+M / Ctrl+Shift+E | Open the model / effort picker |
| Esc | Close the picker or Composer |

For a desktop-wide shortcut, bind the launcher path printed by the installer in your Linux
desktop settings.

## Personal and Work accounts

| Account | Launch command | Profile folder |
|---|---|---|
| Claude Personal | `claude-personal` | `~/.claude-personal` |
| Claude Work | `claude-work` | `~/.claude-work` |
| Codex Personal | `codex-personal` | `~/.codex-personal` |
| Codex Work | `codex-work` | `~/.codex-work` |

Each profile keeps its own sign-in, settings and history. Run its account command and follow the
provider’s sign-in prompt. To install a subset, pass `--account` once for each profile.

```bash
./install-linux.sh --account claude-personal --account codex-work
```

## In Warp

Tabs use the project and account name. Keep them in Warp’s vertical sidebar or use its native
split panes. Composer opens sessions on demand and keeps the Warp menu free of permanent
per-account presets. Your own tab layouts and shortcuts work as before.
The Claude and Codex HUDs show the account, model, effort, context and usage when
the provider supplies those fields. Claude Work uses orange in Composer and its HUD, and a gold
tab from Warp’s named colour slots.

<p align="center">
  <img src="docs/screenshots/linux-warp-codex.png" alt="Live Codex HUD in Warp with the mint Work badge, context meter and usage limits" width="100%">
</p>

## Uninstall

```bash
./uninstall-linux.sh --dry-run
./uninstall-linux.sh
```

The uninstaller removes recorded integration files and HUD entries while preserving your accounts,
projects and conversation history. The [Linux setup guide](warp/INSTALL.md) covers custom profile
folders, keyboard setup, Warp Preview, and what the uninstaller keeps.

## License

[MIT](LICENSE)
