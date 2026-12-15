# Session Composer

A native macOS (SwiftUI + AppKit) new-session screen for cmux. Clicking the
Claude Personal, Claude Work or Codex toolbar icon in cmux opens the composer
with that agent preselected. Pick a project, model, effort and an optional
first prompt, press ⌘↩, and the agent starts interactively in a new cmux
workspace rooted at the project folder.

No Electron, web server, daemon, private API or third-party dependency.

## How it fits together

```
cmux toolbar icon ─► cmux action "compose-<agent>" (cmux.json, newTabInCurrentPane)
   └─► ~/.local/bin/session-composer <agent>        temporary helper tab
         └─► Session Composer.app --agent <agent>   (foreground, native window)
               └─► cmux new-workspace --name … --cwd <project> --command "zsh <one-shot script>"
         helper tab closes itself (cmux close-surface)
```

The composer has to run as a child of a cmux terminal because cmux's socket
only accepts processes started inside cmux (`cmuxOnly`). That is why a helper
tab appears briefly.

The one-shot script lives in `~/.cache/session-composer/run` (mode 0700). It
reads the prompt file and deletes it, deletes itself, `cd`s into the project
(it stops with an error if the folder is missing and never falls back to
another directory), and then execs the same command the original toolbar
action used. The agents launched are:

| Account label | Command (unchanged from your original cmux actions) |
| --- | --- |
| Claude 5X (personal) | `env -u CLAUDE_CONFIG_DIR claude [--model M] [--effort E] [-- prompt]` |
| Claude 10X (work) | `env CLAUDE_CONFIG_DIR="$HOME/.claude-work" claude …` |
| Codex | `codex [--model M] [-c model_reasoning_effort="E"] [prompt]` |

Choosing **Default** for the model or effort passes no flag, so the agent's
own configuration applies. The launcher never writes to agent settings.

### Models and effort
- **Claude**: the documented aliases (Opus, Fable, Sonnet, Haiku) plus Default.
  The effort levels are parsed from `claude --help`. Claude Code has no
  model-listing command, so whether a model is available on each account
  isn't verified.
- **Codex**: models come live from `codex app-server` (`model/list`), including
  each model's supported efforts and their descriptions. Nothing is hardcoded.
- Catalogues are cached in `~/Library/Caches/SessionComposer/`. If live
  discovery fails, the cached list is shown with a stale-data warning.

### Preferences
`~/.config/session-composer/preferences.json` holds:
- recent projects (up to 10)
- favorites
- last agent
- the last model and effort per agent, and per project+agent

Prompt text is never stored.

## Build / update

```sh
~/Code/session-composer/scripts/build.sh            # build, sign ad hoc, install
~/Code/session-composer/scripts/build.sh --no-install
```

This installs `~/Applications/Session Composer.app` and
`~/.local/bin/session-composer`. You don't need to restart cmux.

## Keyboard

| Keys | Action |
| --- | --- |
| ⌘N (in cmux) | Open the composer with the last-used agent |
| ⌘↩ | Start session |
| Esc | Close dropdown, then cancel (no workspace is created) |
| ⌘O | Browse for folder |
| ⌘F | Search projects |
| ⌘1 / ⌘2 / ⌘3 | Claude 5X / Claude 10X / Codex |
| ⇧⌘M · ⇧⌘E · ⇧⌘A | Model · effort · agent dropdowns |
| ↑ ↓ ↩ 1–9 | Navigate and choose in dropdowns |
| Tab | Move focus out of the prompt |

You can also drop a folder onto the window to select it.

## Accounts

Accounts come from `~/.config/cmux-kit/accounts.json`, which cmux-kit's installer
writes. Without that file the composer falls back to Claude 5X, Claude 10X and
Codex. ⌘1…⌘N follow the order of the file.

## Uninstall

Run `../uninstall.sh` from the cmux-kit repo.
