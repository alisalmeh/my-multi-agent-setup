# Multi-Agent Indigo for Codex

Use **Multi-Agent Indigo** in Warp and JetBrains Mono Nerd Font for the folder and branch glyphs. The provider uses Python 3.9+ with the standard library. Git is optional.

From the repository root on the Codex app-server host, register each home you use.

```sh
for home in "$HOME/.codex-personal" "$HOME/.codex-work"; do
  CODEX_HOME="$home" codex mcp add multi-agent-indigo --env "CODEX_HOME=$home" -- python3 -u "$PWD/warp/codex/statusline.py"
done
```

Start a fresh conversation with the same home, for example `CODEX_HOME="$HOME/.codex-work" codex`. In `/statusline`, select **Choose a status line provider** → **Multi-Agent Indigo**. Repeat for Personal. Switch threads to check the model and directory, then narrow the pane to check wrapping. Choose **Default status line** to revert.

The explicit server environment keeps the badge tied to the configured home. The provider matches resolved paths in [accounts.example.json](../accounts.example.json). For custom homes or colors, add `--env "MULTI_AGENT_ACCOUNTS_FILE=/absolute/path/to/accounts.json"` before `-- python3`. Unmatched homes have no badge. Keep the version manifest beside the script.

The first row shows model, effort, the account label and workspace. The second keeps context and allowance **consumed** together. Colours change at 50% and 80%, and reset timers show the time remaining. When the snapshot contains multiple pools, the HUD uses the Codex pool. Codex handles wrapping and supplies the terminal colours. The meter and account label remain distinct with `NO_COLOR` enabled. [Codex status line reference](https://github.com/openai/codex/blob/main/codex-rs/skills/src/assets/samples/create-statusline/SKILL.md)

Run the stdio tests with `cd warp/codex && python3 -B -m unittest -v`.
