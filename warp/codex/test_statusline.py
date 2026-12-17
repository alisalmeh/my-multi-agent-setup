import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import statusline as hud


def exchange(home, *states):
    requests = [("initialize", {}), ("tools/list", {})]
    requests.extend(("resources/read", {
        "uri": hud.URI, "_meta": {"com.openai/codex-statusline-state": state}
    }) for state in states)
    data = "".join(json.dumps(dict(jsonrpc="2.0", id=i, method=m, params=p)) + "\n"
                   for i, (m, p) in enumerate(requests))
    env = dict(os.environ, CODEX_HOME=str(home))
    env.pop("MULTI_AGENT_ACCOUNTS_FILE", None)
    output = subprocess.check_output([sys.executable, hud.__file__], input=data,
                                     text=True, env=env, timeout=5)
    results = [json.loads(line)["result"] for line in output.splitlines()]
    tool, = results[1]["tools"]
    assert tool["_meta"]["openai/ui"]["entrypoints"] == [
        {"type": "statusline", "resourceUri": hud.URI}]
    trees = []
    for result in results[2:]:
        resource, = result["contents"]
        assert resource["uri"] == hud.URI and resource["mimeType"] == "application/json"
        trees.append(json.loads(resource["text"]))
    assert len(trees) == len(states)
    return trees


class FooterTest(unittest.TestCase):
    def test_accounts(self):
        for suffix, color, icon in (("personal", "info", "circle"), ("work", "success", "check")):
            tree, = exchange(Path.home() / (".codex-" + suffix), {})
            badge = tree["children"][0]["children"][0]
            self.assertEqual(badge, hud.node("badge", hud.node("icon", name=icon),
                                             suffix.upper(), color=color))

    def test_threads(self):
        with tempfile.TemporaryDirectory() as cwd:
            subprocess.run(["git", "init", "-q", "-b", "demo", cwd], check=True)
            state = {
                "app": {"ui_extensions_version": 1},
                "thread": {"id": "a", "workspace": {"cwd": cwd},
                           "model": {"display_name": "GPT", "reasoning_level": "high"},
                           "usage": {"context": {"used_tokens": 8000, "context_window_size": 10000}}},
                "account": {"rate_limits": [{"limit_id": "codex",
                    "secondary_limit": {"window_minutes": 300, "used_percent": 0, "resets_at": 1800000000},
                    "primary_limit": {"window_minutes": 10080, "used_percent": 110, "resets_at": None}}]},
            }
            tree, empty = exchange(cwd, state, {"thread": {"id": "b"}})
            self.assertIsNone(empty)
            self.assertEqual(len(tree["children"]), 3)
            for row in tree["children"]:
                self.assertEqual(row["props"]["wrap"], "wrap")
                self.assertEqual(row["props"]["rowGap"], 0)
            for item in ("GPT", "High", "demo", Path(cwd).name, "80% used", "red",
                         "5h", "100% left", "↻", "7d", "0% left"):
                self.assertIn(item, str(tree))

    def test_partial(self):
        self.assertEqual(list(hud.limits([{"primary_limit": {"window_minutes": None,
                                                             "used_percent": 12}}])), [])
        fields = str(hud.context_meter({"used_percentage": 50}))
        self.assertIn("yellow", fields)
        self.assertIn("50% used", fields)
        self.assertIsNone(hud.context_meter({}))

    def test_meter_has_a_visible_empty_track_and_compact_native_fields(self):
        state = {"thread": {"model": {"display_name": "GPT"},
                            "usage": {"context": {"used_percentage": 0}}}}
        tree, = exchange("/unconfigured", state)
        meter = json.dumps(tree, ensure_ascii=False)
        self.assertIn("▱" * 8, meter)
        self.assertNotIn("▰", meter)
        self.assertNotIn("spacer", meter)
        self.assertIn("0%", meter)
        self.assertIn("▰", str(hud.context_meter({"used_percentage": 1})))

    def test_reset_uses_the_remaining_duration(self):
        self.assertEqual(hud.reset_time(3699, 0), " ↻ 1h02m")
        self.assertEqual(hud.reset_time(39, 39), "")
