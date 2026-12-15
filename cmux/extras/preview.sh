#!/bin/bash
# Prints the reference mockup's sample content with the real theme and HUD renderer. Display only.
n=$(date +%s); c=${COLUMNS:-$(tput cols)}
g=$'\e[32m' b=$'\e[34m' m=$'\e[38;2;203;160;247m' d=$'\e[90m' B=$'\e[1m' i=$'\xef\x90\x98' r=$'\e[0m'
clear
printf '%s\n' "${b}~/Code/acme-api${r}   ${m}${i}  feature/auth${r}  ${d}···${r}" "${g}>${r} dotnet test" "" \
  "Restoring projects..." "${g}Build succeeded${r} (0.8s)" "Running tests..." \
  "${g}✓ ${B}Passed!${r}  ${d}24 tests (0 failed) · 3.2s${r}" ""
H=$(mktemp -d); mkdir -p "$H/Code/acme-api"; t="$H/transcript"; echo '{"type":"permission-mode","permissionMode":"auto"}' >"$t"
k="${TMPDIR:-/tmp}/claude-statusline-$UID"; mkdir -p -m 700 "$k"
printf '%s\n%s\n%s\n' "$n" "$H/Code/acme-api" "feature/auth" >"$k/mockup"   # sample branch
HOME="$H" COLUMNS=$((c + 4)) "$HOME/.claude/statusline.sh" <<J
{"session_id":"mockup","transcript_path":"$t","model":{"display_name":"Opus 5.5"},"effort":{"level":"medium"},
"workspace":{"current_dir":"$H/Code/acme-api","project_dir":"$H/Code/acme-api"},"worktree":{"name":"auth-migration"},
"context_window":{"used_percentage":17,"total_input_tokens":66400,"context_window_size":1000000},
"rate_limits":{"five_hour":{"used_percentage":2,"resets_at":$((n+10470))},"seven_day":{"used_percentage":93,"resets_at":$((n+154830))}},
"prompt_cache":{"warm":true,"caching_observed":true,"hit_ratio":0.392,"expires_at":$((n+3590))},
"cost":{"total_duration_ms":42000,"total_cost_usd":0.30}}
J
rm -rf "$H" "$k/mockup"; echo
