# Builds cmux.json from the base UI settings ($base) and the account list (input).
# Every account gets: a direct action (instant launch, keyboard shortcut) and a
# composer action (toolbar button). ⌘N opens the composer with the last-used account.

def shell_home: if startswith("~/") then "\"$HOME/" + .[2:] + "\""
  elif startswith("$HOME/") then "\"" + . + "\"" else @sh end;
def is_default_home($name): . == null or . == "~/" + $name or . == "$HOME/" + $name;
def icon($p): {type: "image", path: $p};

.accounts as $accounts
| ($accounts | map(
    (if .provider == "claude" then ".claude" else ".codex" end) as $name
    | (.home | is_default_home($name)) as $default
    | { key: .id,
        value: ({
          title: .title,
          subtitle: "Open \(.title) in a new tab",
          icon: icon(if .provider == "codex" and $default then "./icons/codex.svg" else "./icons/toolbar/\(.id).svg" end)
        } + (if .shortcut then {shortcut: .shortcut} else {} end)
          + (if .provider == "claude" then
               {type: "command", target: "newTabInCurrentPane",
                command: (if $default then "env -u CLAUDE_CONFIG_DIR claude"
                          else "env CLAUDE_CONFIG_DIR=\(.home | shell_home) claude" end)}
             elif $default then {type: "agent", agent: "codex"}
             else {type: "command", target: "newTabInCurrentPane",
                   command: "env CODEX_HOME=\(.home | shell_home) codex"} end)) }
  ) | from_entries) as $direct
| ($accounts | map({
      key: "compose-\(.id)",
      value: {
        type: "command",
        command: "\"$HOME/.local/bin/session-composer\" \(.id)",
        target: "newTabInCurrentPane",
        title: "New \(.title) Session…",
        subtitle: "Choose project, model and effort",
        keywords: ["composer", "launcher", .provider, .label, .badge] | map(select(. != null) | ascii_downcase) | unique,
        icon: icon("./icons/toolbar/\(.id).svg")
      } }) | from_entries) as $compose
| {
    "compose-session": {
      type: "command",
      command: "\"$HOME/.local/bin/session-composer\"",
      target: "newTabInCurrentPane",
      title: "New Session…",
      subtitle: "Open Session Composer (last-used account)",
      keywords: ["composer", "launcher", "new", "session", "claude", "codex"],
      shortcut: "cmd+n"
    }
  } as $session
| $base
| .actions = ($direct + $session + $compose + (.actions // {}))
| .ui.surfaceTabBar.buttons = (
    [{action: "cmux.newTerminal", title: "Terminal", icon: icon("./icons/toolbar/terminal.svg")}]
    + ($accounts | map({action: "compose-\(.id)", title: .title, icon: icon("./icons/toolbar/\(.id).svg")}))
    + [{action: "gemini", title: "Gemini", icon: icon("./icons/toolbar/gemini.svg")},
       {action: "cmux.newBrowser", title: "Browser", icon: icon("./icons/toolbar/browser.svg")},
       {action: "cmux.splitRight", title: "Split horizontal", icon: icon("./icons/toolbar/split-horizontal.svg")},
       {action: "cmux.splitDown", title: "Split vertical", icon: icon("./icons/toolbar/split-vertical.svg")}])
