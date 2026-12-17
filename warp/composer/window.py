"""Qt Widgets implementation of the upstream Session Composer."""

from functools import lru_cache, partial
from pathlib import Path
import shlex
import time
import unicodedata

from PySide6.QtCore import QByteArray, QEvent, QPoint, QRectF, Qt, QThreadPool, QTimer, Signal
from PySide6.QtGui import (
    QColor, QFontDatabase, QIcon, QKeySequence, QPainter, QPainterPath, QPen, QPixmap, QShortcut,
)
from PySide6.QtSvg import QSvgRenderer
from PySide6.QtWidgets import (
    QApplication, QButtonGroup, QDialog, QFileDialog, QFrame, QGridLayout, QHBoxLayout, QLabel, QLineEdit,
    QPlainTextEdit, QPushButton, QScrollArea, QSizePolicy, QVBoxLayout, QWidget,
)

from warp.launch_session import TAB_COLORS, launch
from . import providers, sessions
from .state import abbreviated_path

ROOT = Path(__file__).parent
PROFILE_ORDER = tuple(TAB_COLORS)
KEY = Qt.Key


def text(value, role=""):
    label = QLabel(value)
    label.setTextFormat(Qt.TextFormat.PlainText)
    label.setObjectName(role)
    return label


def display(value):
    return "".join(char if unicodedata.category(char) not in {"Cc", "Cs"} else " "
                   for char in str(value))


@lru_cache(maxsize=24)
def glyph(provider, accent, size, ratio):
    svg = (ROOT / "assets" / f"{provider}.svg").read_bytes()
    renderer = QSvgRenderer(QByteArray(svg.replace(b"#000", accent.encode("ascii"))))
    pixels = QPixmap(round(size * ratio), round(size * ratio))
    pixels.setDevicePixelRatio(ratio)
    pixels.fill(Qt.GlobalColor.transparent)
    painter = QPainter(pixels)
    renderer.render(painter, QRectF(0, 0, size, size))
    painter.end()
    return pixels


@lru_cache(maxsize=4)
def folder_icon(ratio):
    size = 14
    pixels = QPixmap(round(size * ratio), round(size * ratio))
    pixels.setDevicePixelRatio(ratio)
    pixels.fill(Qt.GlobalColor.transparent)
    painter = QPainter(pixels)
    painter.setRenderHint(QPainter.RenderHint.Antialiasing)
    painter.setPen(QPen(QColor("#A1A1AA"), 1))
    outline = QPainterPath(QPoint(1, 3))
    for x, y in ((5, 3), (6.5, 4.5), (13, 4.5), (13, 11), (1, 11)):
        outline.lineTo(x, y)
    outline.closeSubpath()
    painter.drawPath(outline)
    painter.end()
    return pixels


def button(label, action, role="chip"):
    widget = QPushButton(label)
    widget.setObjectName(role)
    widget.setCursor(Qt.CursorShape.PointingHandCursor)
    widget.clicked.connect(lambda: action())
    return widget


def fixed_label(label, size):
    label.setFont(QFontDatabase.systemFont(QFontDatabase.SystemFont.FixedFont))
    font = label.font()
    font.setPixelSize(size)
    label.setFont(font)


def relative_time(timestamp):
    if timestamp is None:
        return ""
    minutes = max(0, int((time.time() - timestamp) // 60))
    if not minutes:
        return "just now"
    if minutes < 60:
        return f"{minutes} min ago"
    if minutes < 1440:
        return f"{minutes // 60} hr ago"
    return f"{minutes // 1440} d ago"


class ProjectButton(QPushButton):
    double_clicked = Signal()

    def mouseDoubleClickEvent(self, event):
        if event.button() == Qt.MouseButton.LeftButton:
            self.double_clicked.emit()
            event.accept()
        else:
            super().mouseDoubleClickEvent(event)


class Picker(QDialog):
    """Anchored popup with keyboard navigation over its actionable rows."""

    def __init__(self, owner, anchor, width):
        super().__init__(owner, Qt.WindowType.Popup | Qt.WindowType.FramelessWindowHint)
        self.setAttribute(Qt.WidgetAttribute.WA_DeleteOnClose)
        self.setObjectName("picker")
        self.setFixedWidth(width)
        self.anchor = anchor
        self.rows = []
        self.numbered_rows = None
        self.columns = 1
        self.scroller = None
        self.layout = QVBoxLayout(self)
        self.layout.setContentsMargins(6, 6, 6, 6)
        self.layout.setSpacing(2)

    def track(self, widget):
        widget.installEventFilter(self)
        self.rows.append(widget)

    def focus_row(self, widget):
        widget.setFocus()
        if self.scroller is not None:
            self.scroller.ensureWidgetVisible(widget)

    def eventFilter(self, obj, event):
        if event.type() == QEvent.Type.KeyPress:
            key = event.key()
            if key == KEY.Key_Escape:
                self.close()
                return True
            if self.rows and key in (KEY.Key_Down, KEY.Key_Up, KEY.Key_Left, KEY.Key_Right):
                if isinstance(obj, QLineEdit) and key in (KEY.Key_Left, KEY.Key_Right):
                    return False
                delta = {KEY.Key_Down: self.columns, KEY.Key_Up: -self.columns,
                         KEY.Key_Left: -1, KEY.Key_Right: 1}[key]
                current = self.rows.index(obj) if obj in self.rows else -1
                index = 0 if current < 0 else (current + delta) % len(self.rows)
                self.focus_row(self.rows[index])
                return True
            if key in (KEY.Key_Return, KEY.Key_Enter):
                if event.modifiers() & Qt.KeyboardModifier.ControlModifier:
                    self.parentWidget()._start()
                    return True
                target = obj if obj in self.rows else self.rows[0] if self.rows else None
                if target:
                    target.click()
                    return True
            if not isinstance(obj, QLineEdit) and KEY.Key_1 <= key <= KEY.Key_9:
                index = key - KEY.Key_1
                if self.numbered_rows is not None:
                    target = self.numbered_rows.get(index)
                else:
                    target = self.rows[index] if index < len(self.rows) else None
                if target is not None:
                    target.click()
                    return True
        return super().eventFilter(obj, event)

    def place(self):
        self.adjustSize()
        owner = self.parentWidget()
        origin = owner.mapToGlobal(QPoint(0, 0))
        left = origin.x() + 10
        right = origin.x() + owner.width() - self.width() - 10
        top = self.anchor.mapToGlobal(QPoint(0, 0))
        below = top.y() + self.anchor.height() + 6
        bottom = origin.y() + owner.height() - 10
        above = top.y() - origin.y() - 16
        place_below = self.height() <= bottom - below or bottom - below >= above
        self.setMaximumHeight(max(140, bottom - below if place_below else above))
        self.resize(self.width(), min(self.height(), self.maximumHeight()))
        preferred_x = top.x() if self.anchor is owner.folder else top.x() + self.anchor.width() - self.width()
        self.move(max(left, min(right, preferred_x)),
                  below if place_below else top.y() - self.height() - 6)


class ComposerWindow(QWidget):
    catalog_finished = Signal(str, object, str)
    launch_finished = Signal(object, str)

    def __init__(self, accounts, metadata, prefs, account_id, preview=False):
        super().__init__()
        self.accounts, self.metadata, self.prefs = accounts, metadata, prefs
        self.account_id, self.preview = account_id, preview
        self.project = Path(prefs.data["last_project"]) if prefs.data.get("last_project") else None
        if self.project is not None and not self.project.is_dir():
            self.project = None
        self.model, self.effort = prefs.choices(account_id, self.project)
        self.open_picker = None
        self.expanded = False
        self.busy = False
        self.error = ""
        self.active_accounts = {}
        self.catalogs, self.statuses, self.loading = {}, {}, set()
        self.defaults = {}
        self.pool = QThreadPool.globalInstance()
        self.catalog_finished.connect(self._receive_catalog)
        self.launch_finished.connect(self._receive_launch)
        self.setWindowTitle("Session Composer")
        self.resize(880, 580)
        self.setMinimumSize(600, 560)
        self.setAcceptDrops(True)
        self.setStyleSheet((ROOT / "style.qss").read_text(encoding="utf-8"))
        self._build()
        self._setup_shortcuts()
        self._refresh()
        self._catalog()
        self.session_timer = QTimer(self)
        self.session_timer.timeout.connect(self._refresh_sessions)
        self.session_timer.start(2000)
        self._refresh_sessions()
        QTimer.singleShot(0, self.prompt.setFocus)

    @property
    def account(self):
        return self.accounts[self.account_id]

    def _build(self):
        outer = QVBoxLayout(self)
        outer.setContentsMargins(0, 0, 0, 0)
        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        scroll.setFrameShape(QFrame.Shape.NoFrame)
        outer.addWidget(scroll)
        page = QWidget()
        page_layout = QVBoxLayout(page)
        page_layout.setContentsMargins(20, 20, 20, 14)
        scroll.setWidget(page)

        board = QHBoxLayout()
        board.setSpacing(22)
        page_layout.addLayout(board, 1)
        sidebar = QFrame()
        sidebar.setObjectName("projectsPanel")
        sidebar.setMinimumWidth(166)
        sidebar.setMaximumWidth(260)
        projects = QVBoxLayout(sidebar)
        projects.setContentsMargins(10, 12, 10, 12)
        projects.setSpacing(8)
        board.addWidget(sidebar, 1)
        heading = QHBoxLayout()
        heading.addWidget(text("Projects", "sectionTitle"))
        heading.addStretch()
        browse = button("Browse…", self._browse, "quiet")
        heading.addWidget(browse)
        projects.addLayout(heading)
        self.recent_layout = QVBoxLayout()
        self.recent_layout.setSpacing(3)
        projects.addLayout(self.recent_layout)
        projects.addStretch(1)

        content = QWidget()
        board.addWidget(content, 2)
        body = QVBoxLayout(content)
        body.setContentsMargins(0, 8, 0, 0)
        body.setSpacing(10)
        self.folder = button("", partial(self._toggle_picker, "project"), "activeProject")
        self.folder.setIcon(QIcon(folder_icon(self.devicePixelRatioF())))
        self.folder.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        body.addWidget(self.folder)
        self.project_path = text("", "projectPath")
        self.project_path.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        body.addWidget(self.project_path)

        self.agent = text("Accounts", "sectionTitle")
        body.addSpacing(8)
        account_heading = QHBoxLayout()
        account_heading.addWidget(self.agent)
        account_heading.addStretch()
        self.split_button = button("Copy split command", self._copy_split_command, "quiet")
        self.split_button.setToolTip("Copy a command for the selected account and project")
        account_heading.addWidget(self.split_button)
        body.addLayout(account_heading)
        accounts = QGridLayout()
        accounts.setSpacing(8)
        self.account_buttons = {}
        account_group = QButtonGroup(self)
        for index, key in enumerate(self._account_slots()):
            if key not in self.accounts:
                continue
            account = self.accounts[key]
            tile = button(display(account.label), partial(self._select_account, key), "accountTile")
            tile.setCheckable(True)
            account_group.addButton(tile)
            tile.setIcon(QIcon(glyph(account.provider, account.accent, 20, self.devicePixelRatioF())))
            tile.setStyleSheet(
                f"QPushButton:checked {{ border-color: {account.accent}; color: {account.accent}; }}"
            )
            self.account_buttons[key] = tile
            accounts.addWidget(tile, *divmod(index, 2))
        accounts.setColumnStretch(0, 1)
        accounts.setColumnStretch(1, 1)
        body.addLayout(accounts)
        body.addSpacing(8)

        self.card = QFrame()
        self.card.setObjectName("composerCard")
        body.addWidget(self.card)
        card = QVBoxLayout(self.card)
        card.setContentsMargins(10, 16, 10, 10)
        card.setSpacing(8)
        self.prompt = QPlainTextEdit()
        self.prompt.setObjectName("prompt")
        self.prompt.setAccessibleName("Optional initial prompt")
        self.prompt.setPlaceholderText("Describe a task or leave blank to continue from project notes…")
        self.prompt.setTabChangesFocus(True)
        self.prompt.setAcceptDrops(False)
        editor = QHBoxLayout()
        editor.setContentsMargins(8, 0, 8, 0)
        editor.addWidget(self.prompt)
        card.addLayout(editor)
        self.prompt.setFixedHeight(66)
        self.prompt.textChanged.connect(self._resize_prompt)
        self.prompt.installEventFilter(self)

        tools = QHBoxLayout()
        tools.setSpacing(2)
        card.addLayout(tools)
        tools.addStretch(1)
        self.model_chip = button("", partial(self._toggle_picker, "model"))
        self.effort_chip = button("", partial(self._toggle_picker, "effort"))
        for chip in (self.model_chip, self.effort_chip):
            chip.setMaximumWidth(150)
            tools.addWidget(chip)
        tools.addSpacing(6)
        self.send = button("Open in Warp", self._start, "send")
        self.send.setFixedHeight(32)
        self.send.setAccessibleName("Start session")
        tools.addWidget(self.send)
        self.status = text("", "status")
        self.status.setWordWrap(True)
        body.addWidget(self.status)
        self.split_hint = text("", "muted")
        self.split_hint.setWordWrap(True)
        self.split_hint.hide()
        body.addWidget(self.split_hint)
        body.addStretch(1)
        hints = QHBoxLayout()
        hints.addStretch()
        keys = (("Ctrl+Enter", "Start"), ("Ctrl+O", "Browse"), ("Ctrl+F", "Projects"),
                ("Ctrl+1–4", "Agent"), ("Esc", "Close"))
        for key, meaning in keys:
            hints.addWidget(text(key, "keycap"))
            hints.addWidget(text(meaning, "hints"))
            hints.addSpacing(8)
        hints.addStretch()
        page_layout.addLayout(hints)

    def _setup_shortcuts(self):
        actions = {
            "Ctrl+Return": self._start, "Ctrl+Enter": self._start, "Ctrl+O": self._browse,
            "Ctrl+F": partial(self._toggle_picker, "project"),
            "Ctrl+Shift+A": partial(self._toggle_picker, "account"),
            "Ctrl+Shift+M": partial(self._toggle_picker, "model"),
            "Ctrl+Shift+E": partial(self._toggle_picker, "effort"), "Escape": self._escape,
        }
        for index, key in enumerate(self._account_slots()[:9], 1):
            if key in self.accounts:
                actions[f"Ctrl+{index}"] = partial(self._select_account, key)
        for key, action in actions.items():
            QShortcut(QKeySequence(key), self).activated.connect(action)

    def _account_slots(self):
        return (*PROFILE_ORDER, *(key for key in self.accounts if key not in PROFILE_ORDER))

    def _escape(self):
        if self.open_picker:
            self.open_picker.close()
        elif not self.busy:
            self.close()

    def eventFilter(self, obj, event):
        if obj is getattr(self, "prompt", None) and event.type() in (QEvent.Type.FocusIn, QEvent.Type.FocusOut):
            self._card_accent(event.type() == QEvent.Type.FocusIn)
        return super().eventFilter(obj, event)

    def _card_accent(self, focused):
        color = QColor(self.account.accent)
        border = color.name() if self.card.property("dropping") else (
            QColor(round(color.red() * .32 + 56 * .68), round(color.green() * .32 + 57 * .68),
                   round(color.blue() * .32 + 64 * .68)).name() if focused else "#383940")
        self.card.setStyleSheet(f"QFrame#composerCard {{ border-color: {border}; }}")

    def _resize_prompt(self):
        document = self.prompt.document()
        line_count = sum(max(1, block.layout().lineCount()) for block in self._blocks(document))
        height = line_count * (self.prompt.fontMetrics().lineSpacing() + 3) + 10
        self.prompt.setFixedHeight(min(240, max(66, height)))

    @staticmethod
    def _blocks(document):
        block = document.begin()
        while block.isValid():
            yield block
            block = block.next()

    def resizeEvent(self, event):
        super().resizeEvent(event)
        if hasattr(self, "prompt"):
            QTimer.singleShot(0, self._resize_prompt)

    def _selected_model(self):
        catalog = self.catalogs.get(self.account_id, [])
        configured, _ = self.defaults.get(self.account_id, (None, None))
        selected = self.model or configured
        match = next((item for item in catalog if item["id"] == selected), None)
        if match or self.model:
            return match
        return next((item for item in catalog if item.get("recommended")),
                    catalog[0] if catalog else None)

    def _efforts(self):
        return (self._selected_model() or {}).get("efforts", [])

    def _blocking(self):
        if not self.project:
            return "Select a project folder"
        if not self.project.is_dir():
            return "The selected project folder is missing"
        if not self.account.home.is_dir():
            return "The selected account directory is unavailable"
        if self.model and self.account.provider == "codex" and self.catalogs.get(self.account_id) and not self._selected_model():
            return "The saved model is unavailable. Select another model or Default."
        efforts = self._efforts()
        if self.effort and efforts and self.effort not in {e["id"] for e in efforts}:
            return "The selected model does not support this effort level"
        return ""

    def _refresh(self, render_projects=True):
        account = self.account
        for key, tile in self.account_buttons.items():
            tile.setChecked(key == self.account_id)
            tile.setEnabled(not self.busy)
        self._update_session_labels()
        folder = display(self.project.name or self.project) if self.project else "Select folder"
        self.folder.setText(folder + "  ⌄")
        self.folder.setToolTip(str(self.project or "Choose a project folder"))
        self.project_path.setText(display(abbreviated_path(self.project)) if self.project else "")
        self.project_path.setToolTip(str(self.project or ""))
        self.project_path.setVisible(bool(self.project))
        selected = self._selected_model() or {}
        configured, configured_effort = self.defaults.get(self.account_id, (None, None))
        actual = self.model or configured
        model_label = (selected.get("label") if selected.get("id") == actual
                       or (not actual and selected.get("recommended")) else None)
        self.model_chip.setText(display(model_label or self.model or configured or "Default model") + "  ⌄")
        self.model_chip.setAccessibleName("Model: " + self.model_chip.text())
        effort = self.effort or configured_effort or selected.get("default_effort")
        self.effort_chip.setText("ϟ  " + (display(effort).title() if effort else "Default effort"))
        self.effort_chip.setAccessibleName("Reasoning effort: " + self.effort_chip.text())
        issue = self._blocking()
        self.send.setEnabled(not self.busy and not issue)
        self.send.setToolTip(issue or "Start session (Ctrl+Enter)")
        self.send.setText("Opening…" if self.busy else "Open in Warp")
        self.send.setStyleSheet(f"QPushButton:enabled {{ background: {account.accent}; }}")
        self.status.setText(self.error or (issue if self.project else ""))
        self.status.setVisible(bool(self.status.text()))
        self._card_accent(self.prompt.hasFocus())
        if render_projects:
            self._render_recents()
        else:
            for index in range(self.recent_layout.count()):
                widget = self.recent_layout.itemAt(index).widget()
                if widget and widget.objectName() == "projectRow":
                    widget.setProperty("selected", widget.property("path") == str(self.project))
                    widget.style().unpolish(widget)
                    widget.style().polish(widget)

    def _refresh_sessions(self):
        projects = set(self.prefs.projects())
        if self.project is not None:
            projects.add(self.project)
        active = sessions.open_accounts(projects, self.accounts)
        if active != self.active_accounts:
            self.active_accounts = active
            self._update_session_labels()

    def _update_session_labels(self):
        active = self.active_accounts.get(self.project, set())
        for key, tile in self.account_buttons.items():
            label = display(self.accounts[key].label)
            tile.setText(label + ("\n● Open in Warp" if key in active else ""))
        self.split_button.setVisible(bool(active))
        self.split_button.setEnabled(not self.busy)
        for index in range(self.recent_layout.count()):
            row = self.recent_layout.itemAt(index).widget()
            if row is not None and row.objectName() == "projectRow":
                self._project_activity(Path(row.property("path")), row.findChild(QLabel, "projectPath"))

    def _copy_split_command(self):
        if not self.project:
            return
        command = shlex.join(("session-composer", "start", self.account_id,
                              "--here", "--project", str(self.project)))
        QApplication.clipboard().setText(command)
        self.split_hint.setText("Copied. In Warp, click the existing pane, press Ctrl+Shift+D, "
                                "then paste and run the command in the new pane.")
        self.split_hint.show()

    def _project_activity(self, path, label):
        count = len(self.active_accounts.get(path, ()))
        label.setText(f"{count} open" if count else display(abbreviated_path(path)))
        label.setToolTip(str(path))

    def _catalog(self, refresh=False):
        key = self.account_id
        if key in self.loading or (key in self.statuses and not refresh):
            return
        account = self.account
        if key not in self.catalogs:
            self.catalogs[key] = providers.cached_catalog(account)
        self.defaults[key] = providers.defaults(account)
        self.loading.add(key)
        self.statuses[key] = "Discovering models…"
        self._refresh()

        def run():
            try:
                self.catalog_finished.emit(key, providers.discover(account, self.metadata), "")
            except Exception:
                self.catalog_finished.emit(key, None, "Model discovery failed. Default stays available.")

        self.pool.start(run)

    def _receive_catalog(self, key, catalog, error):
        self.loading.discard(key)
        if catalog is not None:
            self.catalogs[key] = catalog
        if self.accounts[key].provider == "claude":
            source = "Official Claude Code aliases · Availability varies by account."
        else:
            source = "Live from Codex"
        self.statuses[key] = (error + (" Showing the last available list." if self.catalogs.get(key) else "")
                              if error else source)
        if key == self.account_id:
            self._refresh()
            if self.open_picker and self.open_picker.kind in ("model", "effort"):
                kind = self.open_picker.kind
                self.open_picker.close()
                self._toggle_picker(kind)

    def _toggle_picker(self, kind):
        if self.busy:
            return
        if self.open_picker:
            old = self.open_picker.kind
            self.open_picker.close()
            if old == kind:
                return
        anchor, width, title = {
            "project": (self.folder, 380, "Search projects"),
            "account": (self.agent, 340, "Agent & account"),
            "model": (self.model_chip, 340, "Model"),
            "effort": (self.effort_chip, 340, "Reasoning effort"),
        }[kind]
        picker = Picker(self, anchor, width)
        picker.kind = kind
        self.open_picker = picker
        picker.finished.connect(partial(self._close_picker, picker))
        if kind != "project":
            header = QHBoxLayout()
            header.addWidget(text(title, "muted"))
            if kind == "model":
                header.addStretch()
                refresh = button("↻", partial(self._catalog, True), "quiet")
                refresh.setAccessibleName("Refresh model list")
                refresh.setEnabled(self.account_id not in self.loading)
                header.addWidget(refresh)
            picker.layout.addLayout(header)

        if kind == "project":
            search = picker.search = QLineEdit()
            search.setPlaceholderText(title)
            search.setAccessibleName(title)
            search.installEventFilter(picker)
            picker.layout.addWidget(search)
            rows = QWidget()
            layout = QVBoxLayout(rows)
            layout.setContentsMargins(0, 0, 0, 0)
            layout.setSpacing(2)
            self._scroll_rows(picker, rows)
            picker.update_projects = partial(self._project_rows, picker, layout)
            search.textChanged.connect(picker.update_projects)
            picker.update_projects("")
            picker.layout.addWidget(button("Browse for folder…", self._browse, "quiet"))
        elif kind == "account":
            grid = QGridLayout()
            grid.setSpacing(4)
            picker.columns = 2
            picker.numbered_rows = {}
            for position, key in enumerate(self._account_slots()):
                account = self.accounts.get(key)
                if account is None:
                    continue
                item = self._option(picker, display(account.label), partial(self._select_account, key),
                                    key == self.account_id)
                item.setIcon(QIcon(glyph(account.provider, account.accent, 18, self.devicePixelRatioF())))
                item.setToolTip(str(account.home))
                picker.numbered_rows[position] = item
                grid.addWidget(item, position // 2, position % 2)
            picker.layout.addLayout(grid)
        else:
            rows = QWidget()
            layout = QVBoxLayout(rows)
            layout.setContentsMargins(0, 0, 0, 0)
            layout.setSpacing(2)
            self._scroll_rows(picker, rows)
            self._catalog_rows(picker, layout, kind)
        picker.place()
        picker.show()
        if kind == "project":
            search.setFocus()
        elif picker.rows:
            picker.focus_row(next((row for row in picker.rows if row.property("selected")),
                                  picker.rows[0]))

    def _close_picker(self, picker, _result):
        if self.open_picker is picker:
            self.open_picker = None
            self.prompt.setFocus()

    @staticmethod
    def _scroll_rows(picker, rows):
        scroller = QScrollArea()
        scroller.setFrameShape(QFrame.Shape.NoFrame)
        scroller.setWidgetResizable(True)
        scroller.setWidget(rows)
        scroller.setMaximumHeight(310)
        picker.scroller = scroller
        picker.layout.addWidget(scroller)

    def _option(self, picker, title, action, selected):
        widget = button(("✓  " if selected else "     ") + title, action, "pickerRow")
        widget.setProperty("selected", selected)
        picker.track(widget)
        return widget

    @staticmethod
    def _clear(layout):
        while layout.count():
            widget = layout.takeAt(0).widget()
            if widget:
                widget.hide()
                widget.deleteLater()

    def _project_rows(self, picker, layout, query):
        picker.rows.clear()
        self._clear(layout)
        projects = self.prefs.projects(query, favorites_first=True)
        favorites = set(self.prefs.data["favorites"])
        if not projects:
            layout.addWidget(text("No matching projects." if query else "No recent projects yet.", "muted"))
        section = None
        for path in projects:
            group = "Favorites" if str(path) in favorites else "Recent"
            if group != section:
                layout.addWidget(text(group, "muted"))
                section = group
            row = self._project_row(path, picker, removable=group == "Recent")
            layout.addWidget(row)
        layout.addStretch()

    def _catalog_rows(self, picker, layout, kind):
        is_model = kind == "model"
        selection = self.model if is_model else self.effort
        action = self._select_model if is_model else self._select_effort
        configured = self.defaults.get(self.account_id, (None, None))[0 if is_model else 1]
        detail = f"Uses account setting: {configured}" if configured else "Uses provider default"
        default = self._option(picker, f"Default\n     {display(detail)}",
                               partial(action, None), selection is None)
        layout.addWidget(default)
        options = self.catalogs.get(self.account_id, []) if is_model else self._efforts()
        if not is_model:
            options = sorted(options, key=lambda item: item["id"] not in providers.EFFORT_DETAILS)
        special = False
        for item in options:
            key = item["id"]
            label = item.get("label") or key.title()
            message = item.get("detail") or ("" if is_model else providers.EFFORT_DETAILS.get(key, ""))
            suffix = "  ·  Recommended" if item.get("recommended") else ""
            if not is_model:
                if key not in providers.EFFORT_DETAILS and not special:
                    layout.addWidget(text("Special modes", "muted"))
                    special = True
                suffix = "  ·  Higher usage" if key in providers.HIGHER_USAGE else ""
                level = ("minimal", "low", "medium", "high", "xhigh", "max", "ultra")
                bars = min(5, max(1, level.index(key))) if key in level else None
                label = (("▮" * bars + "▯" * (5 - bars)) if bars is not None else "∞") + "  " + label
            title = display(label + suffix)
            if message:
                elided = default.fontMetrics().elidedText(display(message),
                                                          Qt.TextElideMode.ElideRight, 288)
                title += "\n     " + elided
            widget = self._option(picker, title, partial(action, key), key == selection)
            if message:
                widget.setToolTip(display(message))
            layout.addWidget(widget)
        if selection and all(item["id"] != selection for item in options):
            layout.addWidget(text(display(selection) + " · Unavailable", "status"))
        if is_model:
            status = text(self.statuses.get(self.account_id, ""), "muted")
            status.setWordWrap(True)
            layout.addWidget(status)
        elif not options:
            layout.addWidget(text("No effort levels reported for this model.", "muted"))
        layout.addStretch()

    def _project_row(self, path, picker=None, removable=True):
        row = QFrame()
        row.setObjectName("projectRow")
        row.setProperty("path", str(path))
        row.setProperty("selected", path == self.project)
        layout = QHBoxLayout(row)
        layout.setContentsMargins(10, 2, 8, 2)
        layout.setSpacing(8)
        exists = path.is_dir()
        git = "  ⎇" if exists and (path / ".git").exists() else ""
        name = display(path.name or path) + git + ("  ·  Missing" if not exists else "")
        icon = text("")
        icon.setPixmap(folder_icon(self.devicePixelRatioF()))
        layout.addWidget(icon)
        block = QVBoxLayout()
        block.setSpacing(0)
        layout.addLayout(block, 1)
        choose = ProjectButton(name)
        choose.setObjectName("projectName")
        choose.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        choose.setToolTip(str(path))
        choose.setAccessibleName(f"{path.name or path}, {path}")
        choose.clicked.connect(lambda: self._select_project(path))
        if not picker:
            choose.double_clicked.connect(partial(self._launch_project, path))
        block.addWidget(choose)
        location = text(display(abbreviated_path(path)), "projectPath")
        fixed_label(location, 11)
        location.setMaximumWidth(540 if not picker else 220)
        location.setSizePolicy(QSizePolicy.Policy.Ignored, QSizePolicy.Policy.Fixed)
        if not picker:
            self._project_activity(path, location)
        block.addWidget(location)
        if picker:
            picker.track(choose)
        favorite = str(path) in self.prefs.data["favorites"]
        star = button("★" if favorite else "☆",
                      partial(self._project_action, self.prefs.toggle_favorite, path), "star")
        star.setAccessibleName(("Unpin " if favorite else "Pin ") + str(path.name))
        layout.addWidget(star)
        if picker:
            timestamp = self.prefs.data["recents"].get(str(path))
            layout.addWidget(text(relative_time(timestamp), "muted"))
        if removable:
            remove = button("×", partial(self._project_action, self.prefs.remove_recent, path), "quiet")
            remove.setAccessibleName("Remove from recents: " + str(path.name))
            layout.addWidget(remove)
        row.setMinimumHeight(44 if picker else 46)
        return row

    def _render_recents(self):
        self._clear(self.recent_layout)
        projects = self.prefs.projects(favorites_first=True)
        for path in projects if self.expanded else projects[:4]:
            self.recent_layout.addWidget(self._project_row(
                path, removable=str(path) in self.prefs.data["recents"]))
        if not projects:
            empty = text("Browse to add a project.", "empty")
            empty.setWordWrap(True)
            self.recent_layout.addWidget(empty)
        if len(projects) > 4:
            label = "Show fewer" if self.expanded else f"Show all {len(projects)}"
            self.recent_layout.addWidget(button(label, self._toggle_recents, "quiet"),
                                        0, Qt.AlignmentFlag.AlignLeft)

    def _toggle_recents(self):
        self.expanded = not self.expanded
        self._render_recents()

    def _project_action(self, action, path):
        try:
            action(path)
        except (OSError, ValueError):
            self.error = "Composer could not save the project change."
        self._refresh()
        if self.open_picker and self.open_picker.kind == "project":
            picker = self.open_picker
            picker.update_projects(picker.search.text())
            picker.search.setFocus()

    def _select_project(self, path, recent=False):
        if self.busy:
            return
        if self.open_picker:
            self.open_picker.close()
        try:
            self.project = self.prefs.select(path, recent)
            self.error = ""
        except (OSError, ValueError):
            self.error = "Choose an accessible folder and check Composer preferences permissions."
        self.model, self.effort = self.prefs.choices(self.account_id, self.project)
        self.split_hint.hide()
        self._refresh_sessions()
        self._refresh(render_projects=recent)
        self.prompt.setFocus()

    def _launch_project(self, path):
        self._select_project(path)
        if self.project == path and not self.error:
            self._start()

    def _browse(self):
        if self.busy:
            return
        if self.open_picker:
            self.open_picker.close()
        path = QFileDialog.getExistingDirectory(self, "Choose a project folder",
                                                str(self.project or Path.home()))
        if path:
            self._select_project(path, recent=True)

    def _select_account(self, key):
        if self.busy:
            return
        if self.open_picker:
            self.open_picker.close()
        if key != self.account_id:
            self.account_id = key
            self.split_hint.hide()
            self.model, self.effort = self.prefs.choices(key, self.project)
            self.error = ""
            self._refresh()
            self._catalog()

    def _select_model(self, key):
        self.model = key
        supported = {e["id"] for e in self._efforts()}
        if self.effort and supported and self.effort not in supported:
            default = (self._selected_model() or {}).get("default_effort")
            self.effort = default if default in supported else None
        self._close_selection()

    def _select_effort(self, key):
        self.effort = key
        self._close_selection()

    def _close_selection(self):
        if self.open_picker:
            self.open_picker.close()
        self.error = ""
        self._refresh()

    def _start(self):
        if self.busy or self._blocking():
            return
        if self.open_picker:
            self.open_picker.close()
        self.busy = True
        self.error = ""
        request = (self.account_id, self.project, self.model, self.effort)
        expected_account = self.account
        prompt = self.prompt.toPlainText()
        self._refresh()

        def run():
            account, project, model, effort = request
            try:
                launch(project, account, model=model, effort=effort, prompt=prompt,
                       accounts_file=self.metadata, preview=self.preview,
                       expected_account=expected_account, handoff=True, color=True)
            except Exception as exc:
                self.launch_finished.emit(request, f"Warp launch failed. {display(exc)}")
            else:
                self.launch_finished.emit(request, "")

        self.pool.start(run)

    def _receive_launch(self, request, error):
        self.busy = False
        self.error = error
        if not error:
            try:
                self.prefs.record_launch(*request)
            except (OSError, ValueError):
                self.prompt.clear()
                self.error = "Warp launch requested. Composer could not save the selections."
            else:
                self.prompt.clear()
                self.close()
                return
        self._refresh()

    def closeEvent(self, event):
        if self.busy:
            event.ignore()
        else:
            super().closeEvent(event)

    def dragEnterEvent(self, event):
        mime = event.mimeData()
        if not self.busy and mime.hasUrls() and len(mime.urls()) == 1 and mime.urls()[0].isLocalFile():
            if Path(mime.urls()[0].toLocalFile()).is_dir():
                self.card.setProperty("dropping", True)
                self._card_accent(self.prompt.hasFocus())
                event.acceptProposedAction()

    def dragLeaveEvent(self, event):
        self.card.setProperty("dropping", False)
        self._card_accent(self.prompt.hasFocus())
        event.accept()

    def dropEvent(self, event):
        self.dragLeaveEvent(event)
        self._select_project(event.mimeData().urls()[0].toLocalFile(), recent=True)
        event.acceptProposedAction()
