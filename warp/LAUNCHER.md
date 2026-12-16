# Linux session launcher

Run from the checkout root with Python 3.9+, Bash, and a Warp build that
supports Tab Config deep links. Linux needs a desktop handler for
`warp://` (or `warppreview://` with `--preview`) and `xdg-open`.
Install and sign in to the official agent CLIs under their selected homes
using the normal provider setup. Each selected home must already exist.
The agent executable must be on the launcher's PATH.

The checked-in metadata selects the four existing Linux profiles. Select a
custom file with `--accounts-file PATH` or `MULTI_AGENT_ACCOUNTS_FILE`. The
same metadata path is passed to the agent for the existing HUDs. The file
should contain account labels, providers, and home paths. Keep credentials
in the providers' own stores.

## Try each account

```bash
python3 -B -m warp.launch_session claude-personal --project "$PWD"
python3 -B -m warp.launch_session claude-work    --project "$PWD"
python3 -B -m warp.launch_session codex-personal --project "$PWD"
python3 -B -m warp.launch_session codex-work     --project "$PWD"
```

Append `--preview` for Warp Preview. Use `--here` to run a profile in the current
terminal. That mode can also back existing account shell functions. Existing
Warp shortcuts and Tab Configs can keep calling those functions.

## Project, model, effort, and prompt

```bash
demo_project=$(mktemp -d)
mkdir -p "$demo_project/Projet café 'demo' &"
python3 -B -m warp.launch_session claude-personal \
  --project "$demo_project/Projet café 'demo' &" \
  --model sonnet --effort high --prompt-stdin <<'PROMPT'
Describe this folder. Treat '$HOME', "quotes", and $(date) as literal text.
Keep the answer to two lines.
PROMPT
```

For Codex, use the same options with a Codex account and a model offered by
that installation. Omit model and effort to use the provider defaults. The
agent CLI validates model and effort availability. Prompts can also be read
from a file with `--prompt-stdin < path/to/prompt.txt`.

## Python API and handoff

```python
from warp.launch_session import launch

uri, tab_config, pending_request = launch(
    "/absolute/path/to/project", "codex-work", effort="high"
)
```

The launcher writes a parameter-free, uniquely named Tab Config under Warp's
XDG data directory and opens it through the documented URI with `xdg-open`.
The title follows `project · account`. Warp tab colors are theme slots.
Magenta, white, and cyan approximate the purple, silver, and mint accents.
Warp Tab Configs accept named theme colors. Claude Work uses Indigo's gold
`yellow` slot because it is closer in hue to `#D97757` than Indigo's pink-red.
The Claude Work HUD badge retains the exact orange.

The Bash startup command consumes a private request once and removes its
temporary files before starting the agent. The launcher clears common
inherited authentication and provider routing overrides. Put profile-specific
settings in the selected home. Missing, duplicate, or redirected homes
fail without switching profiles.

`xdg-open` acknowledges the desktop handoff. Warp may still leave the request
pending if it skips the startup command. New launches prune abandoned
requests older than 24 hours. The CLI prints their paths for manual cleanup.
The initial prompt becomes a CLI argument when the agent starts and may
appear in local process inspection and the agent's conversation history.

```bash
python3 -B -m unittest -v warp.test_launch_session
```
