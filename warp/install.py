"""Install the Linux/Warp integration into the current user's home."""

import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
import tomllib

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from warp.composer.state import xdg_root
from warp.launch_session import (
    AUTH_OVERRIDES, PROFILES, TAB_COLORS, LaunchError, _toml_string, load_accounts,
)

SOURCE = Path(__file__).resolve().parent
SERVER = "multi-agent-indigo"
QT_REQUIREMENT = "PySide6-Essentials==6.12.1"
VENV_CHECK = """
from pathlib import Path
import sys
assert sys.version_info >= (3, 11) and sys.prefix != sys.base_prefix
assert Path(sys.prefix).resolve() == Path(sys.argv[1]).resolve()
"""
QT_CHECK = VENV_CHECK + "from PySide6 import QtCore, QtGui, QtNetwork, QtSvg, QtTest, QtWidgets"


def replace_file(path, content, mode):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temp = Path(handle.name)
        try:
            os.fchmod(handle.fileno(), mode)
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
            temp.replace(path)
        finally:
            temp.unlink(missing_ok=True)


class InstalledFiles:
    """Track only files created by the installer, with their installed contents."""

    def __init__(self, path):
        self.path = path
        if path.is_symlink() or (path.exists() and not path.is_file()):
            raise RuntimeError("Installer file records must be a regular file")
        self.hashes = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
        if not isinstance(self.hashes, dict):
            raise RuntimeError("Invalid installer file records")
        self.components_path = path.with_name("installed-components.json")
        if self.components_path.is_symlink() or (
            self.components_path.exists() and not self.components_path.is_file()
        ):
            raise RuntimeError("Installer component records must be a regular file")
        self.components = (
            json.loads(self.components_path.read_text(encoding="utf-8"))
            if self.components_path.exists()
            else {"version": 1, "legacy": path.exists(), "huds": {}, "venv": None}
        )
        if (not isinstance(self.components, dict) or self.components.get("version") != 1
                or not isinstance(self.components.get("huds"), dict)
                or not isinstance(self.components.get("venv"), (dict, type(None)))):
            raise RuntimeError("Invalid installer component records")

    def save_components(self):
        replace_file(self.components_path, (json.dumps(self.components, indent=2) + "\n").encode(), 0o600)

    def save_files(self):
        replace_file(self.path, (json.dumps(self.hashes, indent=2) + "\n").encode(), 0o600)

    def write(self, path, content, mode=0o644, *, required=False):
        digest = hashlib.sha256(content).hexdigest()
        key = str(path)
        occupied = path.is_symlink() or path.exists()
        if occupied and not path.is_symlink() and path.is_file():
            old = hashlib.sha256(path.read_bytes()).hexdigest()
            if old == digest and (not mode & 0o111 or os.access(path, os.X_OK)):
                return
            occupied = old != self.hashes.get(key)
        if occupied:
            message = f"Keeping existing file {path}"
            if required:
                raise RuntimeError(message + ". Choose a different install location or move that file aside.")
            print(message)
            return
        replace_file(path, content, mode)
        self.hashes[key] = digest
        self.save_files()


def venv_inventory(root, known=None):
    """Describe the files and links in an installer-created environment."""
    inventory = {}
    for path in root.rglob("*"):
        relative = path.relative_to(root).as_posix()
        if known is not None and relative not in known:
            inventory[relative] = "unrecorded"
            continue
        mode = path.lstat().st_mode
        if stat.S_ISLNK(mode):
            entry = "link:" + os.readlink(path)
        elif stat.S_ISDIR(mode):
            entry = "dir"
        elif stat.S_ISREG(mode):
            with path.open("rb") as handle:
                entry = f"file:{stat.S_IMODE(mode):o}:" + hashlib.file_digest(handle, "sha256").hexdigest()
        else:
            entry = "special"
        inventory[relative] = entry
    return inventory


def references_runtime(value, root):
    if isinstance(value, dict):
        return any(references_runtime(item, root) for item in value.values())
    if isinstance(value, list):
        return any(references_runtime(item, root) for item in value)
    if isinstance(value, str):
        if str(root) in value:
            return True
        try:
            return any(str(root) in argument for argument in shlex.split(value))
        except ValueError:
            return False
    return False


def runtime_files():
    paths = ["launch_session.py", "statusline.sh", "composer/style.qss", "codex/statusline.py",
             "codex/ui-extensions-versioning.json"]
    for pattern in ("composer/*.py", "composer/assets/*.svg", "project_registry/*.py"):
        paths.extend(str(path.relative_to(SOURCE)) for path in SOURCE.glob(pattern))
    return paths


def require_program(name):
    result = shutil.which(name)
    if result is None:
        raise RuntimeError(f"Install {name} and make it available on PATH")
    return os.path.abspath(result)


def prepare_python(venv):
    if venv.is_symlink():
        raise RuntimeError("Composer venv must be a local virtual environment directory")
    python = venv / "bin/python"
    pending = venv / ".composer-install-pending"
    if venv.exists():
        if not python.is_file() or not (venv / "pyvenv.cfg").is_file():
            raise RuntimeError(f"Existing path {venv} is not a Composer virtual environment")
        probe = subprocess.run([python, "-IB", "-c", QT_CHECK, venv], capture_output=True)
        if probe.returncode == 0:
            pending.unlink(missing_ok=True)
            print("Using existing Composer virtual environment")
            return python
        if not pending.is_file():
            raise RuntimeError(f"Existing Composer venv at {venv} needs Python 3.11+ and PySide6. "
                               "Repair it or move it aside before reinstalling.")

    uv = require_program("uv")
    if not venv.exists():
        print("Creating an isolated Python 3.11 Composer environment", flush=True)
        subprocess.run([uv, "venv", "--python", "3.11", venv], check=True)
        pending.touch(mode=0o600)
    subprocess.run([python, "-IB", "-c", VENV_CHECK, venv], check=True)
    subprocess.run([uv, "pip", "install", "--python", python, QT_REQUIREMENT], check=True)
    subprocess.run([python, "-IB", "-c", QT_CHECK, venv], check=True)
    pending.unlink()
    return python


def configure_hud(account, python, app, metadata, files):
    """Add only the installer setting. Preserve existing file text and mode."""
    claude = account.provider == "claude"
    path = account.home / ("settings.json" if claude else "config.toml")
    if path.is_symlink() or (path.exists() and not path.is_file()):
        print(f"{account.id}: kept existing {path.name} link or special file")
        return
    original = path.read_bytes() if path.exists() else None
    content = original.decode("utf-8") if original is not None else ("{}\n" if claude else "")

    def remember_existing(value):
        if (str(path) not in files.components["huds"]
                and references_runtime(value, app.parents[1])):
            files.components["huds"][str(path)] = {"provider": account.provider, "external": True}
            files.save_components()

    if claude:
        settings = json.loads(content)
        if not isinstance(settings, dict):
            raise ValueError
        if "statusLine" in settings:
            remember_existing(settings["statusLine"])
            print(f"{account.id}: kept existing Claude status line")
            return
        command = shlex.join(("env", f"MULTI_AGENT_ACCOUNTS_FILE={metadata}",
                              "bash", str(app / "statusline.sh")))
        value = json.dumps(dict(type="command", command=command, refreshInterval=30))
        end = content.rfind("}")
        before = content[:end].rstrip()
        comma = "," if settings else ""
        fragment = f'{comma}\n  "statusLine": {value}\n'
        updated = before + fragment + content[len(before):]
        json.loads(updated)
    else:
        settings = tomllib.loads(content)
        servers = settings.get("mcp_servers", {})
        if not isinstance(servers, dict):
            raise ValueError
        if SERVER in servers:
            remember_existing(servers[SERVER])
            print(f"{account.id}: kept existing Codex MCP server {SERVER}")
            return
        table = "mcp_servers." + SERVER
        fragment = (
            f"\n\n[{table}]\n"
            f"command = {_toml_string(str(python))}\n"
            f'args = ["-IBu", {_toml_string(str(app / "codex/statusline.py"))}]\n'
            f"\n[{table}.env]\n"
            f"CODEX_HOME = {_toml_string(str(account.home))}\n"
            f"MULTI_AGENT_ACCOUNTS_FILE = {_toml_string(str(metadata))}\n"
        )
        updated = content + fragment
        tomllib.loads(updated)
    if path.is_symlink() or (path.read_bytes() if path.exists() else None) != original:
        raise RuntimeError("profile settings changed during installation")
    mode = stat.S_IMODE(path.stat().st_mode) if original is not None else 0o600
    installed = updated.encode("utf-8")
    files.components["huds"][str(path)] = {
        "provider": account.provider,
        "fragment": fragment,
        "value": json.loads(value) if claude else tomllib.loads(fragment)["mcp_servers"][SERVER],
        "created": original is None,
        "mode": mode,
        "installed_sha": hashlib.sha256(installed).hexdigest(),
    }
    files.save_components()
    replace_file(path, installed, mode)
    print(f"{account.id}: added {'Claude HUD' if claude else 'Codex HUD provider'}")


def desktop_exec(path):
    # The desktop entry string layer unescapes before the Exec argument layer.
    escapes = {character: "\\" * 2 + character for character in '"`$'}
    escapes.update({"\\": "\\" * 4, "%": "%%"})
    value = str(path).translate(str.maketrans(escapes))
    return f'"{value}"'


def install(args):
    if sys.platform != "linux":
        raise RuntimeError("The Warp installer requires Linux")
    chosen, source = load_accounts(args.accounts_file)
    selection = args.account or list(chosen)
    if not selection or any(key not in chosen or key not in TAB_COLORS for key in selection):
        raise RuntimeError("Select known account IDs present in the account metadata")
    accounts = [chosen[key] for key in dict.fromkeys(selection)]
    binaries = {provider: require_program(provider) for provider in
                sorted({account.provider for account in accounts})}
    tools = [require_program(name) for name in ("bash", "xdg-open", "xdg-mime")]
    if "claude" in binaries:
        tools.append(require_program("jq"))
    mime = subprocess.run([tools[2], "query", "default", "x-scheme-handler/warp"],
                          capture_output=True, text=True, check=True)
    if not mime.stdout.strip():
        raise RuntimeError("Install Warp Stable and register its warp:// desktop handler")

    data = xdg_root("XDG_DATA_HOME", ".local/share").resolve()
    root = data / "session-composer"
    if any(char in str(root) for char in ("\r", "\n")) or "{{" in str(root):
        raise RuntimeError("The Composer data path cannot contain line breaks or '{{'")
    if root.is_symlink():
        raise RuntimeError("Composer installation directory is a symbolic link")
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    lock = root / "install.lock"
    with lock.open("a") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        install_files(accounts, binaries, tools, source, data, root)


def install_files(accounts, binaries, tools, source, data, root):
    app = root / "app/warp"
    metadata = app / "accounts.example.json"
    local_bin = (Path.home() / ".local/bin").resolve()
    files = InstalledFiles(root / "installed-files.json")
    venv = root / "venv"
    new_venv = not venv.exists()
    if not files.components_path.exists():
        files.save_components()
    python = prepare_python(venv)
    if new_venv and venv.is_dir():
        files.components["venv"] = venv_inventory(venv)
        files.save_components()
    for relative in runtime_files():
        files.write(app / relative, (SOURCE / relative).read_bytes(), required=True)

    # Keep only public display metadata and resolved profile homes in the runtime copy.
    raw = json.loads(source.read_text(encoding="utf-8"))
    rows = {row["id"]: row for row in raw["accounts"]}
    display_fields = ("id", "provider", "label", "title", "accent", "badge", "badgeBackground")
    selected = [
        {key: rows[account.id][key] for key in display_fields if key in rows[account.id]}
        | {"home": str(account.home)} for account in accounts
    ]
    files.write(metadata, (json.dumps({"accounts": selected}, indent=2) + "\n").encode(),
                0o600, required=True)

    directories = dict.fromkeys(str(Path(binary).parent) for binary in (*binaries.values(), *tools))
    search_path = shlex.quote(":".join(directories))
    header = f'#!/usr/bin/env bash\nset -e\nexport PATH={search_path}:"$PATH"\n'
    composer = root / "bin/session-composer"
    composer_command = shlex.join((str(python), "-B", "-m", "warp.composer",
                                  "--accounts-file", str(metadata)))
    contents = (header + f'unset PYTHONHOME PYTHONPATH\ncd -- {shlex.quote(str(app.parent))}\n'
                f'exec {composer_command} "$@"\n').encode()
    files.write(composer, contents, 0o755, required=True)
    files.write(local_bin / composer.name, contents, 0o755)

    warp_data = data / "warp-terminal"
    theme = SOURCE / "themes/multi-agent-indigo.yaml"
    files.write(warp_data / "themes" / theme.name, theme.read_bytes())
    for account in accounts:
        account.home.mkdir(mode=0o700, parents=True, exist_ok=True)
        variable = PROFILES[account.provider]
        home = shlex.quote(str(account.home))
        provider = shlex.quote(binaries[account.provider])
        wrapper = root / "bin" / account.id
        contents = (header + "unset " + " ".join((*PROFILES.values(), *AUTH_OVERRIDES)) + "\n"
                    f'[[ $(cd -P -- {home} 2>/dev/null && pwd -P) == {home} ]] || '
                    '{ printf "%s\\n" "Selected account home changed or is unavailable." >&2; exit 1; }\n'
                    f"export {variable}={home}\n"
                    f"export MULTI_AGENT_ACCOUNTS_FILE={shlex.quote(str(metadata))}\n"
                    f'exec {provider} "$@"\n').encode()
        files.write(wrapper, contents, 0o755, required=True)
        files.write(local_bin / account.id, contents, 0o755)

        template = SOURCE / "tab_configs" / (account.id.replace("-", "_") + ".toml")
        tab = template.read_text(encoding="utf-8").replace(
            f'commands = ["{account.id}"]',
            "commands = [" + _toml_string(shlex.quote(str(wrapper))) + "]",
        )
        tomllib.loads(tab)
        files.write(warp_data / "tab_configs" / ("multi_agent_" + template.name), tab.encode())
        try:
            configure_hud(account, python, app, metadata, files)
        except (OSError, ValueError, RuntimeError):
            print(f"{account.id}: could not safely add the HUD to the existing profile settings")

    desktop = (
        "[Desktop Entry]\nType=Application\nName=Session Composer\n"
        "Comment=Start a Claude Code or Codex session in Warp\n"
        f"Exec={desktop_exec(composer)}\n"
        "Icon=utilities-terminal\nTerminal=false\nCategories=Development;\n"
    )
    files.write(data / "applications/io.github.my-multi-agent-setup.SessionComposer.desktop",
                desktop.encode())
    print(f"Open Session Composer from your application menu, or run {shlex.quote(str(composer))}.")
    print("In Warp, select the Multi-Agent Indigo theme.")
    if "codex" in binaries:
        print("In each new Codex profile, use /statusline to select Multi-Agent Indigo if needed.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--account", action="append", choices=TAB_COLORS,
                        help="install this account; repeat to select multiple (default: all in metadata)")
    parser.add_argument("--accounts-file", type=Path, help="custom account metadata")
    args = parser.parse_args()
    try:
        install(args)
    except (LaunchError, OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
        parser.exit(1, f"Linux installer: {exc}\n")


if __name__ == "__main__":
    main()
