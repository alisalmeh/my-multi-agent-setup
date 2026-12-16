# Multi-Agent Indigo for Codex

Use the Multi-Agent Indigo Warp theme and JetBrains Mono Nerd Font for the rounded badge caps, folder and branch glyphs. The provider uses Python 3.9+ with only the standard library. Git is optional.

From the repository root on the Codex app-server host, register each home you use.

```sh
for home in "$HOME/.codex-personal" "$HOME/.codex-work"; do
  CODEX_HOME="$home" codex mcp add multi-agent-indigo --env "CODEX_HOME=$home" -- python3 -u "$PWD/warp/codex/statusline.py"
done
```

Start a fresh conversation with the same home, for example `CODEX_HOME="$HOME/.codex-work" codex`. In `/statusline`, select **Choose a status line provider** → **Multi-Agent Indigo**. Repeat for Personal. Switch threads to check the model and directory, then narrow the pane to check wrapping. Choose **Default status line** to revert.

The explicit server environment keeps the badge tied to the configured home. The provider matches resolved paths in [accounts.example.json](../accounts.example.json). For custom homes or colors, add `--env "MULTI_AGENT_ACCOUNTS_FILE=/absolute/path/to/accounts.json"` before `-- python3`. Unmatched homes have no badge. Keep the version manifest beside the script.

The second row shows context tokens used versus capacity and allowance **consumed**. Colors change at 50% and 80%. Reset clocks use host local time. With multiple quotas only the Codex pool is shown. Unknown window lengths are skipped. The branch comes from Git in the thread directory and disappears on detached HEAD. The snapshot has no session start or elapsed time, so duration is omitted. Codex handles wrapping at the available width.

Run the stdio tests with `cd warp/codex && python3 -B -m unittest -v`.
