# Linux and Warp

Run the installer from the checkout as your desktop user.

```bash
./install-linux.sh
```

Open **Session Composer** from your application menu. Pick a folder, account,
model and effort, then press **Ctrl+Enter**. Warp opens a tab named
`project · account` in the folder you picked.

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

Pass `--account` once for each profile you want to install.

```bash
./install-linux.sh --account claude-personal --account codex-work
```

For existing profiles in other folders, copy
[accounts.example.json](accounts.example.json) to `accounts.local.json`, edit
the homes or labels, then pass `--accounts-file accounts.local.json`. Keep the
account IDs. Git ignores the local file. The installer uses `CLAUDE_CONFIG_DIR`
or `CODEX_HOME` to keep each account in its own folder.

Run the account's command and follow the provider's sign-in prompt the first
time. The commands are installed under `~/.local/bin`. For an existing
command with the same name, the installer keeps it and the Warp tabs use
their own installed launchers. Profile settings, logins and history stay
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

The [Composer guide](composer/README.md) lists its keyboard shortcuts. To open
it with a desktop-wide shortcut, bind the command printed by the installer
in your desktop's keyboard settings.

For a direct Warp launch, open one of the installed Tab Configs. Warp asks
for a project folder and session name.

```bash
xdg-open 'warp://tab_config/multi_agent_claude_work'
```

## Warp differences

- **Tabs and panes.** Composer opens a native Warp tab per session. Use
  **Ctrl+Shift+D** or **Ctrl+Shift+E** to split right or down. The workspace
  sidebar, pane borders and account toolbar in the macOS screenshots belong
  to cmux. [Warp split panes](https://docs.warp.dev/terminal/windows/split-panes/)
- **Tab colours.** Warp takes tab colours from the active theme's named
  slots. Claude Work uses Indigo's gold slot for its tab and orange for its
  Composer icon and HUD badge. [Warp Tab Config fields](https://docs.warp.dev/terminal/windows/tab-configs/#top-level-fields)
- **Launch status.** Composer gets a desktop dispatch acknowledgement.
  Agent sign-in, model availability and provider errors appear in the tab.
  HUD fields appear as the provider supplies them. The Codex HUD omits
  session duration.
- **Warp Preview.** The checkout launcher accepts `--preview` when the
  `warppreview://` handler is registered. Live testing covered Warp Stable.

See the [launcher guide](LAUNCHER.md) for running straight from the checkout.

## Update

Re-run `./install-linux.sh` with the same account options to refresh the
installed copy. Existing custom HUD settings and conflicting user files take
precedence.

## Uninstall

Close Composer and run the uninstaller with the same `XDG_DATA_HOME` as setup.

```bash
./uninstall-linux.sh --dry-run
./uninstall-linux.sh
```

Uninstall removes recorded, unchanged launch files and reverses the HUD
entries added by the installer. It keeps profiles, credentials, conversation
history, projects, preferences and unrelated provider settings. Reused or
modified environments and edited integration files are preserved. Older
installs can remove their recorded launch files. HUD entries and environments
whose ownership was never recorded stay in place.
