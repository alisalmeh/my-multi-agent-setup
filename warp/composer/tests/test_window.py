import os
from pathlib import Path
import shlex
import tempfile
import unittest
from unittest.mock import patch

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
try:
    from PySide6.QtCore import QPoint, Qt
    from PySide6.QtTest import QTest
    from PySide6.QtWidgets import QApplication, QFrame, QLabel
except ImportError:
    QApplication = None

from warp.composer.state import Preferences
from warp.launch_session import load_accounts


@unittest.skipIf(QApplication is None, "PySide6 is unavailable")
class WindowTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.app = QApplication.instance() or QApplication([])

    def setUp(self):
        from warp.composer.window import ComposerWindow

        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.project = root / "café project"
        self.project.mkdir()
        self.accounts, self.metadata = load_accounts()
        from dataclasses import replace
        for key, account in self.accounts.items():
            profile = root / key
            profile.mkdir()
            self.accounts[key] = replace(account, home=profile)
        self.prefs = Preferences(root / "preferences.json")
        self.discovery = patch.object(ComposerWindow, "_catalog")
        self.discovery.start()
        self.addCleanup(self.discovery.stop)
        self.window = ComposerWindow(self.accounts, self.metadata, self.prefs, "claude-personal")
        self.window.show()
        self.app.processEvents()
        self.addCleanup(self.window.close)

    def test_grid_shortcuts_and_project_browse(self):
        self.window._toggle_picker("account")
        picker = self.window.open_picker
        grid = picker.layout.itemAt(1).layout()
        for row, col, label in ((0, 0, "Claude Personal"), (0, 1, "Claude Work"),
                                (1, 0, "Codex Personal"), (1, 1, "Codex Work")):
            self.assertIn(label, grid.itemAtPosition(row, col).widget().text())
        QTest.keyClick(picker.rows[0], Qt.Key.Key_Right)
        QTest.keyClick(picker.rows[1], Qt.Key.Key_Return)
        self.assertEqual(self.window.account_id, "claude-work")
        self.assertIsNone(self.window.open_picker)
        with patch("warp.composer.window.QFileDialog.getExistingDirectory",
                   return_value=str(self.project)):
            self.window._browse()
        self.assertEqual(self.window.project, self.project)
        self.assertTrue(self.window.send.isEnabled())
        self.assertEqual(self.prefs.projects(), [self.project])

    def test_project_sidebar_and_visible_accounts_fit_the_minimum_size(self):
        projects = self.window.findChild(QFrame, "projectsPanel")
        self.assertLess(projects.geometry().right(), self.window.card.mapTo(self.window, QPoint()).x())
        self.window.account_buttons["codex-personal"].click()
        self.assertEqual(self.window.account_id, "codex-personal")
        self.assertTrue(self.window.account_buttons["codex-personal"].isChecked())
        self.assertFalse(self.window.account_buttons["claude-personal"].isChecked())
        self.window.resize(600, 560)
        self.app.processEvents()
        self.assertEqual(self.window.width(), 600)
        self.assertLess(self.window.send.mapTo(self.window.card, QPoint()).x()
                        + self.window.send.width(), self.window.card.width())

    def test_account_numbers_stay_the_same_in_a_subset(self):
        from PySide6.QtGui import QShortcut
        from warp.composer.window import ComposerWindow

        self.window.close()
        accounts = {key: self.accounts[key] for key in ("claude-work", "codex-work")}
        window = ComposerWindow(accounts, self.metadata, self.prefs, "claude-work")
        window.show()
        self.addCleanup(window.close)
        self.app.processEvents()
        keys = {shortcut.key().toString() for shortcut in window.findChildren(QShortcut)}
        self.assertIn("Ctrl+2", keys)
        self.assertIn("Ctrl+4", keys)
        self.assertNotIn("Ctrl+1", keys)
        window._toggle_picker("account")
        QTest.keyClick(window.open_picker.rows[0], Qt.Key.Key_4)
        self.assertEqual(window.account_id, "codex-work")

    def test_open_account_indicators_and_split_command(self):
        self.assertFalse(self.window.split_button.isVisible())
        self.assertTrue(self.window.findChild(QLabel, "empty").wordWrap())
        self.window._select_project(self.project, recent=True)
        with patch("warp.composer.window.sessions.open_accounts",
                   return_value={self.project: {"claude-work"}}):
            self.window._refresh_sessions()
        self.assertIn("Open in Warp", self.window.account_buttons["claude-work"].text())
        self.assertNotIn("Open in Warp", self.window.account_buttons["codex-personal"].text())
        self.assertTrue(self.window.split_button.isVisible())
        self.window.account_buttons["codex-personal"].click()
        self.window.split_button.click()
        command = shlex.split(self.app.clipboard().text())
        self.assertEqual(command, ["session-composer", "start", "codex-personal",
                                   "--here", "--project", str(self.project)])

    def test_project_search_survives_favorite_and_supports_keyboard_selection(self):
        self.window._select_project(self.project, recent=True)
        other = self.project.with_name("parallel docs")
        other.mkdir()
        self.window._select_project(other, recent=True)
        self.window._toggle_picker("project")
        picker = self.window.open_picker
        picker.search.setText("café")
        self.assertEqual(len(picker.rows), 1)
        self.window._project_action(self.prefs.toggle_favorite, self.project)
        self.assertIs(self.window.open_picker, picker)
        self.assertEqual(picker.search.text(), "café")
        self.assertEqual(len(picker.rows), 1)
        self.app.processEvents()
        QTest.keyClick(picker.search, Qt.Key.Key_Down)
        self.assertTrue(picker.rows[0].hasFocus())
        QTest.keyClick(picker.rows[0], Qt.Key.Key_Return)
        self.assertEqual(self.window.project, self.project)
        self.assertIsNone(self.window.open_picker)

    def test_control_enter_in_model_picker_launches_without_changing_model(self):
        self.window._select_project(self.project, recent=True)
        self.window.model = "sonnet"
        self.window._toggle_picker("model")
        default = self.window.open_picker.rows[0]
        with patch("warp.composer.window.launch") as launch:
            QTest.keyClick(default, Qt.Key.Key_Return, Qt.KeyboardModifier.ControlModifier)
            self.assertTrue(self.window.pool.waitForDone(3000))
            self.app.processEvents()
        self.assertEqual(launch.call_args.kwargs["model"], "sonnet")

    def test_launch_error_keeps_prompt_then_success_persists_choices(self):
        self.window._select_project(self.project, recent=True)
        self.window.model, self.window.effort = "sonnet", "high"
        self.window.prompt.setPlainText("café 'quote'\nsecond line")
        with patch("warp.composer.window.launch", side_effect=OSError("Dispatch failed")) as launch:
            QTest.keyClick(self.window.prompt, Qt.Key.Key_Return, Qt.KeyboardModifier.ControlModifier)
            self.assertTrue(self.window.pool.waitForDone(3000))
            self.app.processEvents()
        self.assertTrue(launch.called)
        self.assertIn("Dispatch failed", self.window.status.text())
        self.assertEqual(self.window.prompt.toPlainText(), "café 'quote'\nsecond line")
        with patch("warp.composer.window.launch") as launch:
            self.window.send.click()
            self.assertTrue(self.window.pool.waitForDone(3000))
            self.app.processEvents()
        args, kwargs = launch.call_args
        self.assertEqual(args, (self.project, "claude-personal"))
        self.assertTrue(kwargs["handoff"])
        self.assertTrue(kwargs["color"])
        self.assertEqual((kwargs["model"], kwargs["effort"], kwargs["prompt"]),
                         ("sonnet", "high", "café 'quote'\nsecond line"))
        self.assertFalse(self.window.isVisible())
        self.assertEqual(self.prefs.choices("claude-personal", self.project), ["sonnet", "high"])
