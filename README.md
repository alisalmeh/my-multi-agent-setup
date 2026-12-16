# My Multi-Agent Setup

A one-command setup for running **Claude Code and Codex side by side** in
**[cmux](https://www.cmux.dev/) on macOS** or **[Warp](https://www.warp.dev/) on Linux**.
Keep up to **two Claude and two Codex accounts** handy, start them with **Session Composer**,
and see model, context and usage at a glance in the terminal.

**[Website](https://ashkanrmk.github.io/my-multi-agent-setup/)** · If it helps you, please ⭐ **star the repo**. It helps others find it.

<p align="center">
  <img src="docs/screenshots/cmux-claude-codex.png" alt="Claude Code and Codex side by side in cmux" width="100%">
</p>

## Quick start

### macOS and cmux

```sh
git clone https://github.com/ashkanRmk/my-multi-agent-setup.git ~/my-multi-agent-setup
~/my-multi-agent-setup/install.sh
```

Press **Enter** at every question to get the default setup: Claude 5X, Claude 10X and Codex.
Then quit and reopen cmux, press **⌘N**, and start your first session.

The installer adds whatever is missing: Command Line Tools, Homebrew, cmux, Claude Code, Codex
and the JetBrains Mono font. It also backs up every file it changes.

### Linux and Warp

Install **Warp Stable** and the agent CLIs you use. Then run this from the checkout.

```bash
./install-linux.sh
```

Open **Session Composer** from your application menu. Pick a folder, account, model and effort,
then press **Ctrl+Enter** to start in a new Warp tab. In Warp, select **Multi-Agent Indigo**
for the tab and terminal colours. In Codex, pick **Multi-Agent Indigo** from `/statusline`.

<p align="center">
  <img src="docs/screenshots/linux-composer.png" alt="Linux Session Composer with a project and prompt ready to launch" width="56%" align="middle">
  <img src="docs/screenshots/linux-composer-accounts.png" alt="Linux Composer account picker with Personal on the left and Work on the right" width="41%" align="middle">
</p>
<p align="center">
  <img src="docs/screenshots/linux-warp-codex.png" alt="A live Codex Work session in Warp with the Multi-Agent Indigo HUD" width="100%">
</p>

The installer gives Composer its own Python environment. Personal and Work profiles keep their
own logins, settings and history. Get the prerequisites, account commands, keyboard shortcuts
and removal instructions in the [Linux setup guide](warp/INSTALL.md).
See [Warp differences](warp/INSTALL.md#warp-differences) for tab colours, HUDs and Preview.

## Features

### Session Composer: start any agent with one shortcut

On macOS, press **⌘N** (or click an account in the toolbar). Pick a project, an account, a model and an
effort level, and optionally type a first prompt. Then press **⌘↩**. The agent starts in a new
cmux workspace in that folder.

<p align="center">
  <img src="docs/screenshots/composer-home.png" alt="Session Composer" width="49%">
  <img src="docs/screenshots/composer-ready.png" alt="Composer with a prompt, Claude 10X, Opus 5.5, High effort" width="49%">
</p>

- **Every account in one menu.** Each account has its own colour and icon. Press **⌘1–⌘4** to switch.
- **Real model lists.** Claude shows its official model aliases, and Codex models are read live
  from your own Codex install.
- **Effort levels** from Low to Max, with a warning on the levels that use more of your plan.
- **Project picker.** It has favourites, recent projects, search and a git badge, and it never
  scans your disk.
- **It remembers your choices.** Model and effort are saved per account and per project, but
  your prompts are never stored.

<p align="center">
  <img src="docs/screenshots/composer-accounts.png" alt="Agent and account picker" width="49%">
  <img src="docs/screenshots/composer-projects.png" alt="Project picker with favourites and recents" width="49%">
</p>
<p align="center">
  <img src="docs/screenshots/composer-claude-models.png" alt="Claude models" width="49%">
  <img src="docs/screenshots/composer-effort.png" alt="Reasoning effort" width="49%">
</p>
<p align="center">
  <img src="docs/screenshots/composer-codex-models.png" alt="Codex models loaded from your Codex install" width="49%">
  <img src="docs/screenshots/composer-codex-work.png" alt="Second Codex account" width="49%">
</p>

### Every agent in its own workspace

Each session opens in its own cmux workspace, named after the project and account (for example
`acme-api · Claude 5X`). The sidebar shows all of them at once, and you can split any
workspace to run Claude and Codex next to each other.

<p align="center">
  <img src="docs/screenshots/cmux-claude-session.png" alt="Claude Code session in cmux" width="49%">
  <img src="docs/screenshots/cmux-codex-session.png" alt="Codex session in cmux" width="49%">
</p>

### Two Claude accounts and two Codex accounts

Keep personal and work subscriptions apart, with no logging in and out. Each account has its own
config folder, so its sessions, history and settings stay separate:

| Account | Default label | Config folder | Toolbar shortcut |
|---|---|---|---|
| Claude 1 | Claude 5X, Personal | `~/.claude` | ⌥⌘1 |
| Claude 2 | Claude 10X, Work | `~/.claude-work` | ⌥⌘2 |
| Codex 1 | Codex | `~/.codex` | ⌃⌥⌘X |
| Codex 2 | Codex Work | `~/.codex-work` | ⌃⌥⌘Z |

You choose how many you want (1–2 Claude, 0–2 Codex) and what to call them. Labels are just
names that help you tell accounts apart.

### Claude Code HUD

A three-row status line that shows what you need at a glance:

<p align="center">
  <img src="docs/screenshots/hud.png" alt="Claude Code HUD" width="100%">
</p>

- **Row 1:** model, effort, the account badge (in that account's colour), folder and git branch.
- **Row 2:** context bar, tokens used, **room left before auto-compact**, and your 5-hour and
  7-day plan limits with reset times.
- **Row 3:** prompt cache hit rate and how long it stays warm, plus session time and cost.

It adapts to narrow panes, and the account badge follows the account each session runs under.

### The cmux look

- A dark Catppuccin Mocha theme with a purple accent, a custom workspace sidebar, and tuned
  pane borders and fonts.
- JetBrains Mono with roomy spacing, plus the *Cmux Indigo* terminal colours.
- A toolbar with one tinted icon per account, plus terminal, Gemini, browser and split buttons.

## Use cases

- **Personal and work, side by side.** Your work repo runs on the work plan in one workspace
  while a side project uses your personal plan in another.
- **Claude and Codex on the same problem.** Start both in the same project and compare their
  approaches.
- **Spread the load across plans.** The HUD shows how close each account is to its 5-hour and
  7-day limits, so you know when to switch.
- **Jump between projects quickly.** ⌘N, pick a recent project, ⌘↩. Each project gets its own
  workspace, already in the right folder.
- **A new Mac in five minutes.** Clone, install and sign in.

## Shortcuts

These are the macOS defaults. See the [Linux Composer shortcuts](warp/composer/README.md) for Warp.

| Keys | Action |
|---|---|
| ⌘N | New session (Session Composer) |
| ⌘↩ | Start the session |
| ⌘1–⌘4 | Switch account in the composer |
| ⇧⌘M / ⇧⌘E | Model / effort menu |
| ⌘O / ⌘F | Browse for a folder / search projects |
| ⌥⌘1, ⌥⌘2 | Start Claude instantly (account 1 / 2) |
| ⌃⌥⌘X, ⌃⌥⌘Z | Start Codex instantly (account 1 / 2) |

## Signing in

The kit leaves logins and tokens in the provider's account store. On macOS, sign in the first
time you use each account:

- **Claude:** click the account's toolbar icon and log in when Claude Code asks.
- **Codex:** run `codex login`, or `CODEX_HOME=~/.codex-work codex login` for the second account.

The installer prints the exact commands at the end.
On Linux, use the [installed account commands](warp/INSTALL.md#accounts-and-sign-in).

## Installer options

On macOS:

```sh
./install.sh                # guided (Enter = default)
./install.sh --yes          # no questions, default accounts
./install.sh --reconfigure  # change your accounts later
./install.sh --home /tmp/x  # dry run: write the config files into /tmp/x only
./uninstall.sh              # put everything back the way it was
```

Re-running the installer is safe: it keeps your accounts and makes a fresh backup. Backups are
saved in `~/.config/cmux-kit/backups/`.

**What it changes:** the cmux config, icons, sidebar and appearance settings, the Ghostty config
and theme, `~/.claude/statusline.sh`, and the `statusLine` entry in each Claude account's
`settings.json`. It also installs `Session Composer.app` in `~/Applications`.

**What it never touches:** logins, tokens, Keychain items, `.claude.json`, plugins,
permissions, hooks and memory files. It doesn't modify cmux itself either: everything goes
through cmux's documented config and CLI.

## Requirements

- **macOS 15 or later.** The installer sets up the core tools. The Gemini and Antigravity
  toolbar buttons use their own optional CLIs.
- **Linux with Warp Stable.** See the [Linux prerequisites](warp/INSTALL.md#requirements).

## Project layout

```
install.sh / uninstall.sh
install-linux.sh / uninstall-linux.sh
config/presets.json          account defaults (labels, colours, folders, shortcuts)
lib/generate-cmux-json.jq    builds cmux.json from your accounts
cmux/                        base UI settings, preferences, icons, sidebar, theme
ghostty/                     terminal config + Cmux Indigo theme
claude/statusline.sh         the HUD
templates/                   tinted toolbar icon templates
composer/                    Session Composer (Swift, no dependencies)
warp/                        Linux Composer, Warp theme and tabs, account launchers and HUDs
```

On macOS, accounts are saved in `~/.config/cmux-kit/accounts.json`. Edit it and re-run
`./install.sh` to change labels, colours or folders.

## License

[MIT](LICENSE). Claude, Codex, OpenAI, Gemini and cmux are trademarks of their respective
owners, and their logos are included only to label the toolbar buttons. This project is not
affiliated with any of them.
