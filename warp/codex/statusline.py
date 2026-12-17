"""A Codex statusline provider using newline-delimited MCP over stdio."""

import json
import math
import os
import subprocess
import time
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
LABEL = "status-metadata"


def node(kind, *children, **props):
    return {"type": kind, "props": props, "children": list(children)}


def text(color, *parts, **props):
    return node("text", *parts, color=color, **props)


def icon(name):
    return node("icon", name=name)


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
            label = compact(entry.get("badge") or entry.get("label") or entry.get("title") or "", 12)
            if label:
                work = entry.get("id") == "codex-work"
                glyph = icon("check" if work else "circle")
                return node("badge", glyph, label, color="success" if work else "info")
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
    return "red" if percent >= 80 else "yellow" if percent >= 50 else "green"


def number(value):
    if type(value) is int or (type(value) is float and math.isfinite(value)):
        return value if value >= 0 else None


def context_meter(ctx):
    used = number(ctx.get("used_tokens"))
    size = number(ctx.get("context_window_size"))
    pct = number(ctx.get("used_percentage"))
    if pct is None and used is not None and size:
        pct = 100 * used / size
    if pct is not None:
        fill = math.ceil(min(100, pct) * 8 / 100)
        meter = []
        if fill:
            meter.append(text(level(pct), "▰" * fill))
        if fill < 8:
            meter.append(text(LABEL, "▱" * (8 - fill)))
        return text(LABEL, "Context ", *meter, text(level(pct), f" {pct:g}% used"))
    if used is not None:
        return text(LABEL, f"Context {used:,} tokens used")
    if size:
        return text(LABEL, f"Context {size:,} tokens")


def reset_time(timestamp, now):
    seconds = (timestamp - now) if timestamp is not None else 0
    if seconds <= 0:
        return ""
    minutes = math.ceil(seconds / 60)
    hours, minutes = divmod(minutes, 60)
    if hours >= 24:
        return f" ↻ {hours // 24}d{hours % 24}h"
    if hours:
        return f" ↻ {hours}h{minutes:02}m"
    return f" ↻ {minutes}m"


def limits(snapshots, now=None):
    # Avoid combining windows from different model-specific quotas.
    snapshots = [item for item in snapshots if isinstance(item, dict)]
    quota = next((s for s in snapshots if s.get("limit_id") == "codex"), None)
    if quota is None and len(snapshots) == 1:
        quota = snapshots[0]
    if not quota:
        return
    windows = {w["window_minutes"]: w for w in
               (quota.get("primary_limit"), quota.get("secondary_limit"))
               if isinstance(w, dict) and w.get("window_minutes")}
    now = time.time() if now is None else now
    for minutes, label in ((300, "5h"), (10080, "7d")):
        window = windows.get(minutes, {})
        pct = number(window.get("used_percent"))
        if pct is None:
            continue
        reset = reset_time(number(window.get("resets_at")), now)
        left = max(0, 100 - pct)
        yield text(LABEL, label + " ", text(level(pct), f"{left:g}% left"), reset)


def row(fields):
    fields = [field for field in fields if field is not None]
    return node("row", *fields, gap=2, rowGap=0, wrap="wrap") if fields else None


def render(state):
    version = (state.get("app") or {}).get("ui_extensions_version", 1)
    # All features used here shipped together in v1.
    if version < SUPPORT["version"]:
        return None
    thread = state.get("thread") or {}
    model = thread.get("model") or {}
    badge = account_badge()
    identity = [badge] if badge else []
    if name := model.get("display_name") or model.get("id"):
        identity.append(text("white", compact(name), weight="bold", maxLines=1))
    if effort := model.get("reasoning_level"):
        identity.append(text(LABEL, compact(effort).capitalize()))
    workspace = []
    if cwd := (thread.get("workspace") or {}).get("cwd"):
        workspace.append(text("blue", icon("code"), " " + compact(Path(cwd).name or "/")))
        if ref := branch(cwd):
            workspace.append(text("status-branch", icon("branch"), " " + compact(ref, 48)))

    ctx = (thread.get("usage") or {}).get("context") or {}
    quotas = (state.get("account") or {}).get("rate_limits") or []
    rows = [line for line in (row(identity), row(workspace),
                              row([context_meter(ctx), *limits(quotas)])) if line]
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
