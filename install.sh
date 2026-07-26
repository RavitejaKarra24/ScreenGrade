#!/usr/bin/env bash

# Install the app built from this source checkout into the current user's
# Applications folder. No administrator password or global security setting is
# required.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="ScreenGrade"
SOURCE_APP="$ROOT_DIR/dist/$APP_NAME.app"
INSTALL_DIR="$HOME/Applications"
INSTALLED_APP="$INSTALL_DIR/$APP_NAME.app"

if ! xcrun --find swift >/dev/null 2>&1; then
    echo "Xcode Command Line Tools are required. Install them with: xcode-select --install" >&2
    exit 1
fi

"$ROOT_DIR/scripts/build-app.sh" release

test -d "$SOURCE_APP"
test -x "$SOURCE_APP/Contents/MacOS/$APP_NAME"

mkdir -p "$INSTALL_DIR"
# The utility restores the captured calibration when it exits. Give a running
# installed copy a chance to do that before replacing its bundle.
pkill -x "$APP_NAME" 2>/dev/null || true
rm -rf "$INSTALLED_APP"
/usr/bin/ditto "$SOURCE_APP" "$INSTALLED_APP"

# This affects only the bundle just built locally from this checkout; it never
# disables Gatekeeper or changes quarantine for unrelated files.
xattr -dr com.apple.quarantine "$INSTALLED_APP" 2>/dev/null || true
/usr/bin/plutil -lint "$INSTALLED_APP/Contents/Info.plist"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$INSTALLED_APP"
test -x "$INSTALLED_APP/Contents/MacOS/$APP_NAME"

open "$INSTALLED_APP"
printf 'Installed and launched %s\n' "$INSTALLED_APP"
