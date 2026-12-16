from .models import Candidate, InvalidProjectError, directory


def discover(root, registered):
    base = directory(root)
    try:
        children = sorted(base.iterdir(), key=lambda p: (p.name.casefold(), p.name))
        return [
            Candidate(p.name, p, p in registered)
            for p in children
            if not p.name.startswith(".") and not p.is_symlink() and p.is_dir()
        ]
    except OSError as exc:
        raise InvalidProjectError(f"Cannot scan {base}: {exc}") from exc
