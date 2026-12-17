"""Desktop entry point for the Linux Session Composer."""

import argparse
from pathlib import Path
import sys
import time

from warp.launch_session import LaunchError, load_accounts
from .state import Preferences


def activate_existing(socket_type, endpoint):
    deadline = time.monotonic() + 1
    while time.monotonic() < deadline:
        peer = socket_type()
        peer.connectToServer(str(endpoint))
        if peer.waitForConnected(50):
            return True
        time.sleep(0.025)
    return False


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--agent", help="preselect an exact account ID")
    parser.add_argument("--accounts-file", type=Path)
    parser.add_argument("--preview", action="store_true", help="target Warp Preview")
    args = parser.parse_args()
    try:
        from PySide6.QtCore import QLockFile, QStandardPaths
        from PySide6.QtNetwork import QLocalServer, QLocalSocket
        from PySide6.QtWidgets import QApplication, QMessageBox
        from .window import ComposerWindow
    except ImportError:
        print("Session Composer requires PySide6. See warp/composer/README.md.", file=sys.stderr)
        return 1

    app = QApplication([sys.argv[0]])
    app.setApplicationName("Session Composer")
    try:
        accounts, metadata = load_accounts(args.accounts_file)
        if not accounts:
            raise LaunchError("No accounts are configured")
        if args.agent is not None and args.agent not in accounts:
            raise LaunchError("The requested account ID is absent from the account metadata")
        prefs = Preferences()
        runtime = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.RuntimeLocation)
        endpoint = Path(runtime or prefs.path.parent) / "warp-session-composer"
        endpoint.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    except (LaunchError, OSError, ValueError, RuntimeError) as exc:
        QMessageBox.critical(None, "Session Composer", str(exc))
        return 1

    instance_lock = QLockFile(str(endpoint) + ".lock")
    instance_lock.setStaleLockTime(0)
    if not instance_lock.tryLock(0):
        if not activate_existing(QLocalSocket, endpoint):
            QMessageBox.warning(None, "Session Composer", "The existing Composer could not be activated.")
            return 1
        return 0

    server = QLocalServer()
    try:
        server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
        QLocalServer.removeServer(str(endpoint))
        if not server.listen(str(endpoint)):
            QMessageBox.warning(None, "Session Composer", "The desktop activation socket is unavailable.")
        last = prefs.data.get("last_account")
        account_id = args.agent or (last if last in accounts else next(iter(accounts)))
        window = ComposerWindow(accounts, metadata, prefs, account_id, args.preview)

        def activate():
            while server.hasPendingConnections():
                peer = server.nextPendingConnection()
                peer.disconnectFromServer()
                peer.deleteLater()
            window.showNormal()
            window.raise_()
            window.activateWindow()

        server.newConnection.connect(activate)
        window.show()
        return app.exec()
    finally:
        server.close()
        instance_lock.unlock()


if __name__ == "__main__":
    raise SystemExit(main())
