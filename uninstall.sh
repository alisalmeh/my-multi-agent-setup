#!/bin/zsh
# Restores everything cmux-kit changed, from the backup made by the FIRST
# install (the state before cmux-kit), and removes Session Composer.
#   ./uninstall.sh            restore and remove
#   ./uninstall.sh --home DIR undo a sandbox install in DIR
setopt err_exit pipe_fail no_unset
TARGET=$HOME SANDBOX=0
[[ ${1:-} == --home ]] && { TARGET=${2:A}; SANDBOX=1; }

KITCONF=$TARGET/.config/cmux-kit
backup=$(ls -d "$KITCONF"/backups/*(N/) 2>/dev/null | sort | head -1)
[[ -n $backup ]] || { print -u2 "No cmux-kit backup found in $KITCONF/backups — nothing to undo."; exit 1; }
print "Restoring from ${backup/#$HOME/~}"

for f in .config/cmux/cmux.json .config/ghostty/config .claude/statusline.sh \
         "Library/Application Support/com.cmuxterm.app/config.ghostty"; do
  if [[ -f $backup/$f ]]; then cp -p "$backup/$f" "$TARGET/$f"; print "  restored ~/$f"
  elif [[ -f $TARGET/$f ]]; then rm -f "$TARGET/$f"; print "  removed  ~/$f (did not exist before)"; fi
done

# Claude settings: restore the saved copy, otherwise just drop the statusLine we added.
if [[ -f $KITCONF/accounts.json ]]; then
  jq -r '.accounts[] | select(.provider == "claude") | .home // "~/.claude"' "$KITCONF/accounts.json" |
  while read -r h; do
    dir=${h/#\~/$TARGET}; dir=${dir/#\$HOME/$TARGET}
    saved=$backup/claude-settings/${dir:t}.settings.json
    if [[ -f $saved ]]; then cp -p "$saved" "$dir/settings.json"
    elif [[ -f $dir/settings.json ]]; then
      jq 'del(.statusLine)' "$dir/settings.json" >"$dir/settings.json.new" && mv "$dir/settings.json.new" "$dir/settings.json"
    fi
    print "  restored ${dir/#$TARGET/~}/settings.json"
  done
fi

if (( ! SANDBOX )); then
  if [[ -f $backup/cmux-preferences.tsv ]]; then
    while IFS=$'\t' read -r key type value; do
      if [[ $type == - ]]; then defaults delete com.cmuxterm.app "$key" 2>/dev/null || true
      else defaults write com.cmuxterm.app "$key" "-$type" "$value"; fi
    done <"$backup/cmux-preferences.tsv"
    print "  restored cmux preferences"
  fi
  rm -rf "$HOME/Applications/Session Composer.app" "$HOME/.local/bin/session-composer" \
         "$HOME/.config/session-composer" "$HOME/Library/Caches/SessionComposer" "$HOME/.cache/session-composer"
  print "  removed Session Composer"
  [[ -n ${CMUX_SURFACE_ID:-} ]] && CMUX_QUIET=1 cmux reload-config >/dev/null 2>&1 || true
fi
rm -f "$KITCONF/accounts.json"
print "Done. Backups stay in ${KITCONF/#$HOME/~}/backups. Reopen cmux to finish."
