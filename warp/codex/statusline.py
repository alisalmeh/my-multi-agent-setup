"""A Codex statusline provider using newline-delimited MCP over stdio."""

import json
import os
import re
import subprocess
from datetime import datetime
from pathlib import Path
import sys


URI = "ui://multi-agent-indigo/footer"
TOOL = {
    "name": "statusline",
    "title": "Multi-Agent Indigo",
    "description": "Show the current model, workspace and usage in the Codex footer.",
    "inputSchema": {"type": "object", "properties": {}},
    "_meta": {
        "openai/ui": {"entrypoints": [{"type": "statusline", "resourceUri": URI}]}
    },
}


HERE = Path(__file__).resolve().parent
SUPPORT = json.loads((HERE / "ui-extensions-versioning.json").read_text(encoding="utf-8"))
INDIGO = "#1A1B2A"
MAUVE = "#CBA0F7"
LABEL = "#B4B7CB"


def node(kind, *children, **props):
    return {"type": kind, "props": props, "children": list(children)}


def text(color, *parts, **props):
    return node("text", *parts, color=color, **props)


def compact(value, size=24):
    name = " ".join("".join(c for c in value if c.isprintable()).split())
    return name if len(name) <= size else name[:size - 1] + "…"


def account_badge():
    filename = os.getenv("MULTI_AGENT_ACCOUNTS_FILE") or HERE.parent / "accounts.example.json"
    try:
        home = Path(os.getenv("CODEX_HOME") or "~/.codex").expanduser().resolve()
        accounts = json.loads(Path(filename).expanduser().read_text(encoding="utf-8"))["accounts"]
        for entry in accounts:
            if entry.get("provider") != "codex" or not entry.get("home"):
                continue
            profile = entry["home"]
            if profile == "$HOME" or profile.startswith("$HOME/"):
                profile = str(Path.home()) + profile[5:]
            if Path(profile).expanduser().resolve() != home:
                continue
            accent = entry.get("accent", "#E5E7EB")
            bg = entry.get("badgeBackground", "#343544")
            if not all(re.fullmatch("#[0-9a-fA-F]{6}", c) for c in (accent, bg)):
                continue
            label = compact(entry.get("badge") or entry.get("label") or entry.get("title") or "", 12)
            if label:
                body = node("row", text(accent, label, weight="bold"), gap=0, background=bg)
                return node("row", text(bg, ""), body, text(bg, ""), gap=0)
    except (OSError, RuntimeError, ValueError, TypeError, KeyError, AttributeError):
        return None


def branch(cwd):
    try:
        return subprocess.check_output(
            ["git", "symbolic-ref", "--quiet", "--short", "HEAD"],
            cwd=cwd, stderr=subprocess.DEVNULL, timeout=0.4,
            encoding="utf-8", errors="replace",
            env={k: v for k, v in os.environ.items() if not k.startswith("GIT_")},
        ).strip()
    except (OSError, ValueError, subprocess.SubprocessError):
        return ""


def level(percent):
    return "#F07A9C" if percent >= 80 else "#F5D06A" if percent >= 50 else "#94E08F"


def context_fields(ctx):
    used, size = ctx.get("used_tokens"), ctx.get("context_window_size")
    pct = ctx.get("used_percentage")
    if pct is None and used is not None and size:
        pct = 100 * used / size
    if pct is not None:
        fill = max(0, min(10, int(pct / 10 + 0.5)))
        yield text(LABEL, "Ctx ", text(level(pct), "█" * fill),
                   text("#3A3B4E", "█" * (10 - fill)), text(level(pct), f" {pct:g}%"))
    if used is not None:
        yield text("#CDD0E0", f"{used:,}/{size:,}" if size else f"{used:,} used")
    elif size:
        yield text(LABEL, f"{size:,} window")


def limits(snapshots):
    # Avoid combining windows from different model-specific quotas.
    quota = next((s for s in snapshots if s.get("limit_id") == "codex"), None)
    if quota is None and len(snapshots) == 1:
        quota = snapshots[0]
    if not quota:
        return
    windows = {w["window_minutes"]: w for w in
               (quota.get("primary_limit"), quota.get("secondary_limit"))
               if w and w.get("window_minutes")}
    for minutes, label in ((300, "5H"), (10080, "7D")):
        window = windows.get(minutes, {})
        pct = window.get("used_percent")
        if pct is None:
            continue
        reset = ""
        if window.get("resets_at") is not None:
            try:
                when = datetime.fromtimestamp(window["resets_at"])
                reset = when.strftime(" ↻ %H:%M" if minutes == 300 else " ↻ %a %H:%M")
            except (OverflowError, OSError, ValueError):
                pass
        yield text(LABEL, label + " ", text(level(pct), f"{pct:g}%"), reset)


def render(state):
    version = (state.get("app") or {}).get("ui_extensions_version", 1)
    # All features used here shipped together in v1.
    if version < SUPPORT["version"]:
        return None
    thread = state.get("thread") or {}
    model = thread.get("model") or {}
    left, right = [], []
    if name := model.get("display_name") or model.get("id"):
        left.append(text(MAUVE, "◆ " + compact(name), weight="bold", maxLines=1))
    if effort := model.get("reasoning_level"):
        left.append(text("#F0D7D0", "| " + compact(effort).capitalize()))
    if badge := account_badge():
        left.append(badge)
    if cwd := (thread.get("workspace") or {}).get("cwd"):
        right.append(text("#7AA7F7", " " + compact(Path(cwd).name or "/"), maxLines=1))
        if ref := branch(cwd):
            right.append(text(MAUVE, " " + compact(ref), maxLines=1))

    ctx = (thread.get("usage") or {}).get("context") or {}
    quotas = (state.get("account") or {}).get("rate_limits") or []
    rows = []
    for start, end in ((left, right), (list(context_fields(ctx)), list(limits(quotas)))):
        if start or end:
            spacer = [{"type": "spacer"}] if start and end else []
            rows.append(node("row", *start, *spacer, *end, gap=1, rowGap=0,
                             wrap="wrap", background=INDIGO))
    return node("col", *rows, gap=0) if rows else None


def respond(method, params):
    if method == "initialize":
        return {
            "protocolVersion": "2025-06-18",
            "capabilities": {"tools": {}, "resources": {}},
            "serverInfo": {"name": "multi-agent-indigo", "version": "1.0"},
        }
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [TOOL]}
    if method == "tools/call":
        if params.get("name") != TOOL["name"]:
            raise ValueError("Unknown tool name")
        return {
            "content": [{"type": "text", "text": f"The statusline resource is {URI}."}]
        }
    if method == "resources/list":
        return {
            "resources": [
                {"name": "footer", "uri": URI, "mimeType": "application/json"}
            ]
        }
    if method == "resources/templates/list":
        return {"resourceTemplates": []}
    if method == "resources/read":
        if params.get("uri") != URI:
            raise ValueError("Unknown resource URI")
        state = params.get("_meta", {}).get("com.openai/codex-statusline-state", {})
        return {
            "contents": [
                {
                    "uri": URI,
                    "mimeType": "application/json",
                    "text": json.dumps(render(state), ensure_ascii=False),
                }
            ]
        }
    raise KeyError(method)


def main():
    for line in sys.stdin.buffer:
        reply = {"jsonrpc": "2.0", "id": None}
        try:
            request = json.loads(line)
            if not isinstance(request, dict) or not isinstance(
                request.get("method"), str
            ):
                reply["error"] = {"code": -32600, "message": "Invalid request"}
            elif "id" not in request:
                continue
            else:
                reply["id"] = request["id"]
                reply["result"] = respond(request["method"], request.get("params", {}))
        except json.JSONDecodeError:
            reply["error"] = {"code": -32700, "message": "Parse error"}
        except KeyError:
            reply["error"] = {"code": -32601, "message": "Method not found"}
        except (TypeError, ValueError, AttributeError):
            reply["error"] = {"code": -32602, "message": "Invalid parameters"}
        print(json.dumps(reply), flush=True)


if __name__ == "__main__":
    main()
