#!/bin/zsh
# Build, bundle, sign (ad hoc) and install Session Composer.
set -euo pipefail
root=${0:A:h:h}
cd "$root"
app_name="Session Composer"
dest="$HOME/Applications/$app_name.app"
build="$root/.build/bundle/$app_name.app"

swift build -c release
bin=$(swift build -c release --show-bin-path)/SessionComposer

rm -rf "$build"
mkdir -p "$build/Contents/MacOS" "$build/Contents/Resources"
cp "$bin" "$build/Contents/MacOS/SessionComposer"
cp Support/Info.plist "$build/Contents/Info.plist"
iconset="$root/.build/AppIcon.iconset"
rm -rf "$iconset"; swift scripts/make-icon.swift "$iconset"
iconutil -c icns "$iconset" -o "$build/Contents/Resources/AppIcon.icns"
codesign --force --sign - --timestamp=none "$build"

if [[ ${1:-} != "--no-install" ]]; then
  mkdir -p "$HOME/Applications" "$HOME/.local/bin" "$HOME/.cache/session-composer"
  rm -rf "$dest"
  cp -R "$build" "$dest"
  install -m 755 Support/session-composer "$HOME/.local/bin/session-composer"
  echo "Installed $dest and ~/.local/bin/session-composer"
fi
