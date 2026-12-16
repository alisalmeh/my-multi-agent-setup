from dataclasses import dataclass
from pathlib import Path


class RegistryError(Exception):
    """Base error for registry clients."""


class InvalidProjectError(RegistryError):
    """Invalid name or directory."""


class DuplicateProjectError(RegistryError):
    """Another registration uses this directory or ID."""


class ProjectNotFoundError(RegistryError):
    """Unknown project ID."""


class RegistryStorageError(RegistryError):
    """Invalid registry data or storage failure."""


@dataclass(frozen=True)
class Project:
    id: str
    name: str
    path: Path

    @property
    def exists(self) -> bool:
        try:
            return self.path.is_dir()
        except OSError:
            return False

    def record(self) -> dict:
        return {"id": self.id, "name": self.name, "path": str(self.path)}


@dataclass(frozen=True)
class Candidate:
    name: str
    path: Path
    registered: bool


def directory(value) -> Path:
    try:
        if str(value).strip():
            path = Path(value).expanduser().resolve(strict=True)
            if path.is_dir():
                return path
    except (OSError, RuntimeError, TypeError, ValueError):
        pass
    raise InvalidProjectError(f"Expected an accessible directory: {value!r}")


def display_name(value: str) -> str:
    if not isinstance(value, str) or not value.strip() or "\0" in value:
        raise InvalidProjectError("Expected a non-empty display name")
    return value.strip()
