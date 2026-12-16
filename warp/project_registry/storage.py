import fcntl
import json
import os
import tempfile
from contextlib import contextmanager
from pathlib import Path
from uuid import UUID

from .models import Project, RegistryStorageError


def default_path() -> Path:
    base = Path(os.environ.get("XDG_CONFIG_HOME", ""))
    if not base.is_absolute():
        base = Path.home() / ".config"
    path = base / "session-composer" / "projects.json"
    try:
        checkout = Path(__file__).resolve().parents[2]
        if (checkout / ".git").exists() and checkout in path.resolve().parents:
            raise RegistryStorageError("Registry configuration must be outside the checkout")
    except (OSError, RuntimeError) as exc:
        raise RegistryStorageError(f"Cannot resolve {path}: {exc}") from exc
    return path


def _unique_keys(pairs):
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError("duplicate JSON key")
    return result


def _decode(raw: str) -> list[Project]:
    data = json.loads(raw, object_pairs_hook=_unique_keys)
    if not isinstance(data, dict) or data.keys() != {"version", "projects"}:
        raise ValueError("invalid registry structure")
    if type(data["version"]) is not int or data["version"] != 1:
        raise ValueError("unsupported registry version")
    if not isinstance(data["projects"], list):
        raise ValueError("expected a project list")
    projects = []
    ids, paths = set(), set()
    for row in data["projects"]:
        if (not isinstance(row, dict) or row.keys() != {"id", "name", "path"}
                or not all(isinstance(v, str) and v.strip() and "\0" not in v
                           for v in row.values())):
            raise ValueError("invalid project record")
        uid, name, path = row["id"], row["name"], Path(row["path"])
        if str(UUID(uid)) != uid or uid in ids:
            raise ValueError("invalid or duplicate project ID")
        # Validate spelling without requiring a currently mounted directory.
        if (not path.is_absolute() or path.anchor != "/" or ".." in path.parts
                or str(path) != row["path"] or path in paths):
            raise ValueError("invalid or duplicate project path")
        ids.add(uid)
        paths.add(path)
        projects.append(Project(uid, name, path))
    return projects


class Storage:
    def __init__(self, path: Path):
        self.path = path

    def read(self) -> list[Project]:
        try:
            if self.path.is_symlink():
                raise RegistryStorageError("Refusing a symbolic link as registry file")
            return _decode(self.path.read_text(encoding="utf-8"))
        except FileNotFoundError:
            return []
        except (OSError, ValueError, RecursionError) as exc:
            raise RegistryStorageError(f"Cannot read {self.path}: {exc}") from exc

    @contextmanager
    def transaction(self):
        try:
            self.path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            # Lock a stable inode because the registry itself is replaced.
            with self.path.with_name(self.path.name + ".lock").open("a") as lock:
                fcntl.flock(lock, fcntl.LOCK_EX)
                projects = self.read()
                yield projects
                self._write(projects)
        except (OSError, UnicodeError) as exc:
            raise RegistryStorageError(f"Cannot update {self.path}: {exc}") from exc

    def _write(self, projects):
        data = {"version": 1, "projects": [p.record() for p in projects]}
        temp = tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=self.path.parent, delete=False
        )
        try:
            with temp:
                json.dump(data, temp, ensure_ascii=False, indent=2)
                temp.write("\n")
                temp.flush()
                os.fsync(temp.fileno())
            os.replace(temp.name, self.path)
        finally:
            Path(temp.name).unlink(missing_ok=True)
