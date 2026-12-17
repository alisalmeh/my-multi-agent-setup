# Linux and Warp

## Requirements

- **Warp Stable** with a registered `warp://` handler.
- **Python 3.11+**, Bash and `xdg-utils`. Install **uv** for a fresh setup.
- **Claude Code**, **Codex**, or both on `PATH`. Claude profiles also need **jq**.
- **Git** for branch names in the HUDs. **JetBrainsMono Nerd Font Mono** for
  the folder, branch and badge glyphs.

The installer puts PySide6 Essentials in an isolated Python 3.11 environment
under `${XDG_DATA_HOME:-$HOME/.local/share}/session-composer/venv`. It reuses a
working Composer environment already there.

## Accounts and sign-in

| Account | Launch command | Config folder | Badge |
|---|---|---|---|
| Claude Personal | `claude-personal` | `~/.claude-personal` | Purple |
| Claude Work | `claude-work` | `~/.claude-work` | Orange |
| Codex Personal | `codex-personal` | `~/.codex-personal` | Silver |
| Codex Work | `codex-work` | `~/.codex-work` | Mint |

For existing profiles in other folders, copy
[accounts.example.json](accounts.example.json) to `accounts.local.json`, edit
the homes or labels, then pass `--accounts-file accounts.local.json`. Keep the
account IDs. Git ignores the local file. The installer uses `CLAUDE_CONFIG_DIR`
or `CODEX_HOME` to keep each account in its own folder.

Run the account's command and follow the provider's sign-in prompt the first
time. The commands are installed under `~/.local/bin`. For an existing
command with the same name, the installer keeps it and the Warp tabs use
the resolved provider executable and profile metadata. Profile settings, logins and history stay
in their existing folders.

## The Warp look

- **Theme.** Select **Multi-Agent Indigo** in Warp and choose
  **JetBrainsMono Nerd Font Mono**. Turn on vertical tabs if you want the
  session list beside the terminal. [Warp appearance settings](https://docs.warp.dev/getting-started/quickstart/customizing-warp/)
- **Claude HUD.** Composer launches the selected profile with its own HUD.
  The installer adds a `statusLine` entry when that setting is absent and
  keeps an existing custom HUD.
- **Codex HUD.** The installer registers **Multi-Agent Indigo** in each
  selected Codex profile. In a fresh session, use `/statusline` → **Choose a
  status line provider** → **Multi-Agent Indigo** to activate it.

Open a project from Composer for account switching with shared notes.
For a reusable four-account tab, run
`session-composer layout --project /path/to/project`. This opens the layout
and saves it in Warp’s **+** menu. Add `--name "Project Name"` to set its display
name. It requires all four installed profiles.

The individual account commands pass arguments through to the provider.
To start a session with the shared checkpoint in an existing pane, use
`session-composer start codex-personal --here --project /path/to/project`.
Pass `--no-color` for a monochrome session.

## Warp differences

- **Tabs and panes.** Composer opens a native Warp tab per session. Use
  **Ctrl+Shift+D** or **Ctrl+Shift+E** to split right or down. Warp supplies
  the tabs, sidebar and pane styling. [Warp split panes](https://docs.warp.dev/terminal/windows/split-panes/)
- **Tab colours.** Warp takes tab colours from the active theme's named
  slots. Claude Work uses Indigo's gold slot for its tab and orange for its
  Composer icon and HUD badge. [Warp Tab Config fields](https://docs.warp.dev/terminal/windows/tab-configs/#top-level-fields)
- **Launch status.** Composer gets a desktop dispatch acknowledgement.
  Agent sign-in, model availability and provider errors appear in the tab.
  HUD fields appear as the provider supplies them. The Codex HUD omits
  session duration.
- **Warp Preview.** The checkout launcher accepts `--preview` when the
  `warppreview://` handler is registered. Live testing covered Warp Stable.

## Run from the checkout

Use Python 3.11+ with PySide6 Essentials in a virtual environment for the
desktop app. The standalone launcher uses the standard library.

```bash
python3 -B -m warp.composer --agent claude-work
python3 -B -m warp.launch_session codex-personal --project "$PWD" --handoff
```

Both entry points accept `--accounts-file PATH` and `--preview`.
The launcher also accepts `--here` to run in the current terminal,
`--model`, `--effort`, and `--prompt-stdin`. Initial prompts are CLI arguments
and may appear in local process inspection and provider history.
The [standalone Project Registry](project_registry/README.md) is available
from the checkout for users who manage project references by CLI.

## Update

Re-run `./install-linux.sh` with the same account options to refresh the
installed copy. The update removes earlier per-account Warp presets that still
match the installer records. Edited presets, custom layouts and shortcuts
are preserved.

Close Composer before uninstalling and use the same `XDG_DATA_HOME` as setup.
The uninstaller preserves edited integration files, preferences, and any
environment or HUD setting whose ownership was never recorded.
