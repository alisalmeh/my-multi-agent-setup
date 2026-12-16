# Session Composer for Linux

The Composer opens one interactive Claude Code or Codex session in Warp.
It uses the same account metadata and Warp launch mechanism as the
[standalone launcher](../LAUNCHER.md).

Use the [Linux installer](../INSTALL.md) for the desktop application entry and
isolated Python environment. The commands below run the Composer from a
development checkout.

Use Python 3.11 or later with PySide6, a Linux desktop, Bash, `xdg-open`, and
Warp with Tab Config deep-link support. The enabled provider CLIs must be on
the desktop application's PATH and their account homes must exist.
PySide6 Essentials provides the required Qt Widgets, SVG, Network, and
Qt Test modules. Version 6.12.1 was tested in an isolated environment.
Full PySide6 also supplies these modules. Use a virtual environment for
desktop installations.

From the checkout root, with the environment activated

```bash
python3 -B -m warp.composer
python3 -B -m warp.composer --agent claude-work
python3 -B -m warp.composer --accounts-file /absolute/path/to/accounts.json
```

Append `--preview` for Warp Preview. A desktop shortcut can invoke the same
module with its working directory set to the checkout root. If Composer
is already open, a second invocation focuses the current draft. Ctrl+Enter starts
the session. Ctrl+O browses, Ctrl+F searches projects, Ctrl+1–4 selects an
account, and Ctrl+Shift+A/M/E opens the account, model, or effort picker.
Escape dismisses the picker or closes the Composer.

Browsing or dropping a directory adds it to recents. Click a recent project
to select it, or double-click to start. Favorite and remove controls update
history only. Preferences are stored in the XDG configuration directory
under `session-composer/preferences.json`. The standalone Project Registry
and its data can still be used independently. The prompt stays out of
preferences. Once the agent starts its prompt may be visible through local
process inspection and stored by the agent in its own history.

Desktop focus and window decoration vary by compositor. Warp confirms the
desktop handoff without returning a tab ID or confirming agent startup.
The account badge and Composer use the exact colors in account metadata.
Warp tab colors still use the existing named Indigo theme slots.

Run the Composer tests from the checkout root

```bash
QT_QPA_PLATFORM=offscreen python3 -B -m unittest discover -s warp/composer/tests -v
```
