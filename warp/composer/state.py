"""Path-based project history and launch preferences."""

from contextlib import contextmanager
import fcntl
import json
import os
from pathlib import Path
import tempfile
import time

from warp.project_registry.models import directory


def xdg_root(variable, fallback):
    path = Path(os.environ.get(variable, ""))
    return path if path.is_absolute() else Path.home() / fallback


def abbreviated_path(path):
    try:
        relative = Path(path).relative_to(Path.home())
    except ValueError:
        return str(path)
    return "~" if relative == Path(".") else f"~/{relative}"


def atomic_json(path, data):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                     delete=False) as handle:
        temp = Path(handle.name)
        try:
            json.dump(data, handle, ensure_ascii=True)
            handle.flush()
            os.fsync(handle.fileno())
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


class Preferences:
    def __init__(self, path=None):
        self.path = path or xdg_root("XDG_CONFIG_HOME", ".config") / "session-composer/preferences.json"
        self.data = self._read()

    def _read(self):
        try:
            with self.path.open(encoding="utf-8") as handle:
                data = json.load(handle)
        except FileNotFoundError:
            return dict(version=1, recents={}, favorites=[], accounts={}, projects={})
        if (not isinstance(data, dict) or type(data.get("version")) is not int
                or data["version"] != 1
                or any(not isinstance(data.get(key), dict)
                       for key in ("recents", "accounts", "projects"))
                or not isinstance(data.get("favorites"), list)):
            raise ValueError("Unsupported or damaged Composer preferences")
        if (any(not isinstance(path, str) or not Path(path).is_absolute()
                for path in [*data["recents"], *data["favorites"]])
                or any(type(stamp) not in (int, float) or not 0 <= stamp <= 253402300799
                       for stamp in data["recents"].values())
                or any(not isinstance(value, str) for value in
                       [data[key] for key in ("last_project", "last_account") if key in data])):
            raise ValueError("Invalid project history in Composer preferences")

        def valid_choice(choice):
            return (isinstance(choice, list) and len(choice) == 2
                    and all(value is None or isinstance(value, str) for value in choice))

        if (not all(valid_choice(choice) for choice in data["accounts"].values())
                or not all(isinstance(projects, dict) and all(
                    valid_choice(choice) for choice in projects.values())
                    for projects in data["projects"].values())):
            raise ValueError("Invalid account selections in Composer preferences")
        return data

    @contextmanager
    def _edit(self):
        self.path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        with self.path.with_suffix(".lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            data = self._read()
            yield data
            atomic_json(self.path, data)
            self.data = data

    def choices(self, account, path):
        return self.data["projects"].get(account, {}).get(
            str(path), self.data["accounts"].get(account, (None, None))
        )

    @staticmethod
    def _touch(data, path):
        recents = data["recents"]
        recents[path] = time.time()
        data["recents"] = dict(sorted(recents.items(), key=lambda item: -item[1])[:10])

    def select(self, path, recent=False):
        path = str(directory(path)) if recent else str(path)
        with self._edit() as data:
            data["last_project"] = path
            if recent:
                self._touch(data, path)
        return Path(path)

    def toggle_favorite(self, path):
        path = str(path)
        with self._edit() as data:
            favorites = data["favorites"]
            if path in favorites:
                favorites.remove(path)
            else:
                favorites.append(path)

    def remove_recent(self, path):
        path = str(path)
        with self._edit() as data:
            data["recents"].pop(path, None)
            if data.get("last_project") == path:
                data.pop("last_project")

    def record_launch(self, account, path, model, effort):
        path = str(path)
        with self._edit() as data:
            data["last_account"], data["last_project"] = account, path
            data["accounts"][account] = [model, effort]
            data["projects"].setdefault(account, {})[path] = [model, effort]
            self._touch(data, path)

    def projects(self, query="", favorites_first=False):
        recents = list(self.data["recents"])
        favorites = self.data["favorites"]
        ordered = dict.fromkeys(favorites + recents if favorites_first else recents + favorites)
        query = query.strip().casefold()
        return [Path(path) for path in ordered
                if query in path.casefold() or query in abbreviated_path(path).casefold()]
