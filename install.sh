#!/bin/zsh
# cmux-kit installer: cmux look, toolbar, Session Composer, Claude Code HUD,
# and 1–2 Claude / 0–2 Codex accounts. Safe to re-run; backs up what it replaces.
#
#   ./install.sh                 guided install (Enter accepts every default)
#   ./install.sh --yes           no questions: saved accounts, or 2 Claude + 1 Codex
#   ./install.sh --reconfigure   ask the account questions again
#   ./install.sh --home DIR      write config files into DIR only (preview/test;
#                                skips Homebrew, cmux preferences and the app build)
setopt err_exit pipe_fail no_unset

KIT=${0:A:h}
TARGET=$HOME
ASSUME_YES=0 RECONFIGURE=0 SANDBOX=0
while (( $# )); do
  case $1 in
    -y|--yes) ASSUME_YES=1 ;;
    --reconfigure) RECONFIGURE=1 ;;
    --home) shift; TARGET=${1:A}; SANDBOX=1 ;;
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) print -u2 "Unknown option: $1 (see --help)"; exit 2 ;;
  esac
  shift
done

# ---- output -----------------------------------------------------------------
if [[ -t 1 ]]; then
  B=$'\e[1m' D=$'\e[2m' R=$'\e[0m' P=$'\e[38;2;199;155;234m' G=$'\e[38;2;148;224;143m'
  Y=$'\e[38;2;245;208;106m' E=$'\e[38;2;240;122;156m'
else B= D= R= P= G= Y= E=; fi
step() { print -r -- ""; print -r -- "${P}◆${R} ${B}$1${R}"; }
ok()   { print -r -- "  ${G}✓${R} $1"; }
note() { print -r -- "  ${D}$1${R}"; }
warn() { print -r -- "  ${Y}!${R} $1"; }
die()  { print -r -- "  ${E}✗ $1${R}" >&2; exit 1; }
ask() {  # ask "Question" default → $REPLY. Reads piped answers too (scripted installs).
  if (( ASSUME_YES )); then REPLY=$2; return; fi
  local answer=""
  if [[ -t 0 ]]; then read -r "answer?  ${B}$1${R} ${D}[$2]${R} " || true
  else read -r answer || true; fi
  REPLY=${answer:-$2}
}

print -r -- ""
print -r -- "${P}${B}  cmux-kit${R}  ${D}cmux look · Session Composer · Claude HUD · accounts${R}"
(( SANDBOX )) && print -r -- "  ${Y}Sandbox:${R} writing into ${TARGET} only"

# ---- 1. requirements ----------------------------------------------------------
step "Checking requirements"
[[ $(uname -s) == Darwin ]] || die "cmux-kit needs macOS."
macos=$(sw_vers -productVersion); (( ${macos%%.*} >= 15 )) || die "macOS 15 or later is required (found $macos)."
ok "macOS $macos"

if (( ! SANDBOX )); then
  if ! xcode-select -p >/dev/null 2>&1; then
    warn "Apple Command Line Tools are needed to build Session Composer."
    xcode-select --install 2>/dev/null || true
    die "Finish the Command Line Tools install in the window that opened, then run ./install.sh again."
  fi
  ok "Command Line Tools"

  if ! command -v brew >/dev/null 2>&1; then
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [[ -x $b ]] && eval "$($b shellenv)"; done
  fi
  if ! command -v brew >/dev/null 2>&1; then
    ask "Homebrew is not installed. Install it now? (y/n)" y
    [[ $REPLY == [yY]* ]] || die "Homebrew is required: https://brew.sh"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [[ -x $b ]] && eval "$($b shellenv)"; done
  fi
  ok "Homebrew"
fi
command -v jq >/dev/null 2>&1 || { (( SANDBOX )) && die "jq is required."; brew install jq; }
ok "jq"

# ---- 2. accounts ----------------------------------------------------------------
ACCOUNTS=$TARGET/.config/cmux-kit/accounts.json
PRESETS=$KIT/config/presets.json
step "Accounts"
if [[ -f $ACCOUNTS ]] && (( ! RECONFIGURE )) && jq -e '.accounts | length > 0' "$ACCOUNTS" >/dev/null 2>&1; then
  note "Using saved accounts (run with --reconfigure to change):"
else
  note "Labels are just names so you can tell accounts apart. Press Enter to keep a default."
  ask "How many Claude accounts? (1 or 2)" 2; claude_n=$REPLY
  [[ $claude_n == [12] ]] || die "Choose 1 or 2 Claude accounts."
  ask "How many Codex accounts? (0, 1 or 2)" 1; codex_n=$REPLY
  [[ $codex_n == [012] ]] || die "Choose 0, 1 or 2 Codex accounts."
  list='[]'
  for kind n in claude $claude_n codex $codex_n; do
    for (( i = 0; i < n; i++ )); do
      preset=$(jq -c --arg k "$kind" --argjson i "$i" '.[$k][$i]' "$PRESETS")
      label=$(jq -r .label <<<"$preset") role=$(jq -r '.title | split(" ") | .[1:] | join(" ")' <<<"$preset")
      ask "${(C)kind} account $((i + 1)) label:" "$label"; label=$REPLY
      if (( n > 1 )); then
        (( i == 0 )) && fallback=Personal || fallback=Work
        ask "  …is it for (e.g. Personal, Work):" "${role:-$fallback}"; role=$REPLY
      else role=""; fi
      preset=$(jq -c --arg label "$label" --arg role "$role" --arg kind "${(C)kind}" '
        .label = $label
        | .badge = ($label | sub("^(?i)(claude|codex) +"; "") | if . == "" then $label else . end)
        | (if $role != "" then .title = "\($kind) \($role)" | .descriptor = "\($role) account" else .title = $kind end)' <<<"$preset")
      list=$(jq -c --argjson a "$preset" '. + [$a]' <<<"$list")
    done
  done
  mkdir -p "${ACCOUNTS:h}"
  jq -n --argjson a "$list" '{accounts: $a}' >"$ACCOUNTS"
fi
jq -r '.accounts[] | "\(.provider)\t\(.label)\t\(.home)"' "$ACCOUNTS" | while IFS=$'\t' read -r p l h; do
  ok "$l  ${D}($p · $h)${R}"
done
has_codex=$(jq '[.accounts[] | select(.provider == "codex")] | length' "$ACCOUNTS")

# ---- 3. apps and fonts ------------------------------------------------------------
if (( ! SANDBOX )); then
  step "Installing apps"
  if [[ -d /Applications/cmux.app || -d $HOME/Applications/cmux.app ]]; then ok "cmux"
  else brew install --cask cmux && ok "cmux installed"; fi
  if command -v claude >/dev/null 2>&1; then ok "Claude Code"
  else brew install --cask claude-code && ok "Claude Code installed"; fi
  if (( has_codex > 0 )); then
    if command -v codex >/dev/null 2>&1; then ok "Codex"
    else
      command -v npm >/dev/null 2>&1 || brew install node
      npm install -g @openai/codex && ok "Codex installed"
    fi
  fi
  if ls ~/Library/Fonts/JetBrainsMono* /Library/Fonts/JetBrainsMono* >/dev/null 2>&1; then ok "JetBrains Mono font"
  else brew install --cask font-jetbrains-mono && ok "JetBrains Mono font installed"; fi
fi

# ---- 4. backup ------------------------------------------------------------------------
stamp=$(date +%Y%m%d-%H%M%S)
BACKUP=$TARGET/.config/cmux-kit/backups/$stamp
step "Backing up current files"
mkdir -p "$BACKUP"
for f in .config/cmux/cmux.json .config/ghostty/config .claude/statusline.sh \
         "Library/Application Support/com.cmuxterm.app/config.ghostty"; do
  [[ -f $TARGET/$f ]] && { mkdir -p "$BACKUP/${f:h}"; cp -p "$TARGET/$f" "$BACKUP/$f"; }
done
jq -r '.accounts[] | select(.provider == "claude") | .home // "~/.claude"' "$ACCOUNTS" | while read -r h; do
  dir=${h/#\~/$TARGET}; dir=${dir/#\$HOME/$TARGET}
  [[ -f $dir/settings.json ]] && { mkdir -p "$BACKUP/claude-settings"; cp -p "$dir/settings.json" "$BACKUP/claude-settings/${dir:t}.settings.json"; }
done
if (( ! SANDBOX )); then
  while IFS=$'\t' read -r key type value; do
    [[ -z $key || $key == \#* ]] && continue
    if old=$(defaults read com.cmuxterm.app "$key" 2>/dev/null); then
      t=$(defaults read-type com.cmuxterm.app "$key" | sed 's/Type is //')
      case $t in boolean) t=bool;; integer) t=int;; esac
      printf '%s\t%s\t%s\n' "$key" "$t" "$old"
    else printf '%s\t-\t-\n' "$key"; fi
  done <"$KIT/cmux/preferences.tsv" >"$BACKUP/cmux-preferences.tsv"
fi
ok "Saved to ${BACKUP/#$HOME/~}"

# ---- 5. cmux ----------------------------------------------------------------------------
step "cmux look and toolbar"
CMUX=$TARGET/.config/cmux
mkdir -p "$CMUX/icons/toolbar" "$CMUX/sidebars" "$CMUX/extras"
cp "$KIT"/cmux/icons/*.svg "$CMUX/icons/"
cp "$KIT"/cmux/icons/toolbar/*.svg "$CMUX/icons/toolbar/"
cp "$KIT"/cmux/sidebars/*.js "$CMUX/sidebars/"
cp "$KIT"/cmux/extras/* "$CMUX/extras/"
# One toolbar icon per account, tinted with its accent.
jq -c '.accounts[]' "$ACCOUNTS" | while read -r a; do
  id=$(jq -r .id <<<"$a") provider=$(jq -r .provider <<<"$a")
  accent=$(jq -r '.accent // "#E5E7EB"' <<<"$a")
  stroke=$(jq -r --arg c "$accent" '.iconStroke // $c' <<<"$a")
  fill=$(jq -r --arg c "$accent" '.iconFill // $c' <<<"$a")
  bg=$(jq -r '.iconBackground // "#292a3b"' <<<"$a")
  sed -e "s/{{BG}}/$bg/" -e "s/{{STROKE}}/$stroke/" -e "s/{{FILL}}/$fill/" \
    "$KIT/templates/$provider-icon.svg" >"$CMUX/icons/toolbar/$id.svg"
done
{
  print -r -- "// Generated by cmux-kit ($stamp). Re-run cmux-kit/install.sh to regenerate;"
  print -r -- "// your previous file is in ${BACKUP/#$HOME/~}."
  jq --argjson base "$(<"$KIT/cmux/cmux.base.json")" -f "$KIT/lib/generate-cmux-json.jq" "$ACCOUNTS"
} >"$CMUX/cmux.json.new"
mv "$CMUX/cmux.json.new" "$CMUX/cmux.json"
ok "cmux.json, toolbar icons, sidebar"

mkdir -p "$TARGET/.config/ghostty/themes"
cp "$KIT/ghostty/config" "$TARGET/.config/ghostty/config"
cp "$KIT"/ghostty/themes/* "$TARGET/.config/ghostty/themes/"
THEMEFILE="$TARGET/Library/Application Support/com.cmuxterm.app/config.ghostty"
mkdir -p "${THEMEFILE:h}"
{
  [[ -f $THEMEFILE ]] && sed '/^# cmux themes start$/,/^# cmux themes end$/d' "$THEMEFILE"
  print -r -- "# cmux themes start"
  print -r -- "theme = $(<"$KIT/cmux/theme")"
  print -r -- "# cmux themes end"
} >"$THEMEFILE.new"
mv "$THEMEFILE.new" "$THEMEFILE"
ok "Terminal font, spacing and theme ($(<"$KIT/cmux/theme" | sed 's/.*dark://'))"

if (( ! SANDBOX )); then
  while IFS=$'\t' read -r key type value; do
    [[ -z $key || $key == \#* ]] && continue
    defaults write com.cmuxterm.app "$key" "-$type" "$value"
  done <"$KIT/cmux/preferences.tsv"
  ok "Sidebar, colours and appearance preferences"
fi

# ---- 6. Claude Code HUD and accounts ----------------------------------------------------
step "Claude Code HUD"
mkdir -p "$TARGET/.claude"
install -m 755 "$KIT/claude/statusline.sh" "$TARGET/.claude/statusline.sh"
jq -r '.accounts[] | select(.provider == "claude") | "\(.label)\t\(.home // "~/.claude")"' "$ACCOUNTS" |
while IFS=$'\t' read -r label h; do
  dir=${h/#\~/$TARGET}; dir=${dir/#\$HOME/$TARGET}
  mkdir -p "$dir"; [[ -s $dir/settings.json ]] || print '{}' >"$dir/settings.json"
  jq '.statusLine = {type: "command", command: "~/.claude/statusline.sh", refreshInterval: 30}' \
    "$dir/settings.json" >"$dir/settings.json.new" && mv "$dir/settings.json.new" "$dir/settings.json"
  ok "$label  ${D}(${dir/#$TARGET/~}/settings.json → statusLine)${R}"
done
jq -r '.accounts[] | select(.provider == "codex") | .home // "~/.codex"' "$ACCOUNTS" | while read -r h; do
  dir=${h/#\~/$TARGET}; dir=${dir/#\$HOME/$TARGET}; mkdir -p -m 700 "$dir"
done

# ---- 7. Session Composer ---------------------------------------------------------------
if (( ! SANDBOX )); then
  step "Building Session Composer"
  note "First build takes about a minute."
  "$KIT/composer/scripts/build.sh" >"$BACKUP/composer-build.log" 2>&1 ||
    die "Build failed. Log: ${BACKUP/#$HOME/~}/composer-build.log"
  ok "~/Applications/Session Composer.app"
  ok "~/.local/bin/session-composer"
fi

# ---- 8. apply ------------------------------------------------------------------------------
step "Done"
if (( SANDBOX )); then
  ok "Files written under $TARGET"
else
  if [[ -n ${CMUX_SURFACE_ID:-} ]] && command -v cmux >/dev/null 2>&1; then
    CMUX_QUIET=1 cmux reload-config >/dev/null 2>&1 && ok "cmux config reloaded"
  fi
  note "Quit and reopen cmux once so the sidebar and appearance settings apply."
fi
print -r -- ""
print -r -- "  ${B}Sign in once per account${R} ${D}(nothing is stored by cmux-kit):${R}"
jq -r '.accounts[] | [.provider, .label, (.home // "")] | @tsv' "$ACCOUNTS" | while IFS=$'\t' read -r p l h; do
  case $p in
    claude) print -r -- "   ${P}•${R} $l: click its toolbar icon in cmux; Claude Code asks you to log in the first time." ;;
    codex)
      if [[ -z $h || $h == "~/.codex" || $h == '$HOME/.codex' ]]; then print -r -- "   ${P}•${R} $l: run  codex login"
      else print -r -- "   ${P}•${R} $l: run  CODEX_HOME=$h codex login"; fi ;;
  esac
done
print -r -- ""
print -r -- "  ${B}Shortcuts:${R} ⌘N new session · toolbar icons pick the account · ⌘↩ start"
print -r -- "  ${D}Undo everything: ./uninstall.sh${R}"
print -r -- ""
