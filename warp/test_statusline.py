import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class ClaudeStatuslineTest(unittest.TestCase):
    def test_explicit_profile_beats_transcript_and_padded_width_is_decimal(self):
        bash = Path(__file__).with_name("statusline.sh")
        metadata = bash.with_name("accounts.example.json")
        with tempfile.TemporaryDirectory() as home:
            state = {
                "model": {"display_name": "Sonnet"},
                "transcript_path": f"{home}/.claude-work/projects/demo/session.jsonl",
                "context_window": {"used_percentage": 35},
            }
            env = dict(os.environ, HOME=home, CLAUDE_CONFIG_DIR=f"{home}/.claude-personal",
                       MULTI_AGENT_ACCOUNTS_FILE=str(metadata))
            for columns in ("120", "008"):
                result = subprocess.run(["bash", bash], input=json.dumps(state), text=True,
                                        env=dict(env, COLUMNS=columns), capture_output=True,
                                        check=True, timeout=5)
                self.assertEqual(result.stderr, "")
                self.assertIn("35%", result.stdout)
                if columns == "120":
                    self.assertIn("PERSONAL", result.stdout)
                    self.assertNotIn("WORK", result.stdout)
