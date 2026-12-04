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
STAGED_APP="$INSTALL_DIR/.$APP_NAME.app.installing"
PREVIOUS_APP="$INSTALL_DIR/.$APP_NAME.app.previous"

if ! xcrun --find swift >/dev/null 2>&1; then
    echo "Xcode Command Line Tools are required. Install them with: xcode-select --install" >&2
    exit 1
fi

"$ROOT_DIR/scripts/build-app.sh" release

test -d "$SOURCE_APP"
test -x "$SOURCE_APP/Contents/MacOS/$APP_NAME"

mkdir -p "$INSTALL_DIR"

# Stage and verify the new copy first, so a failed copy never costs the
# working installation.
rm -rf "$STAGED_APP"
/usr/bin/ditto "$SOURCE_APP" "$STAGED_APP"
# This affects only the bundle just built locally from this checkout; it never
# disables Gatekeeper or changes quarantine for unrelated files.
xattr -dr com.apple.quarantine "$STAGED_APP" 2>/dev/null || true
/usr/bin/plutil -lint "$STAGED_APP/Contents/Info.plist" >/dev/null
/usr/bin/codesign --verify --deep --strict "$STAGED_APP"
test -x "$STAGED_APP/Contents/MacOS/$APP_NAME"

# Ask a running copy to quit and wait until it really has. ScreenGrade handles
# SIGTERM by handing the display back and switching off any black & white
# filter it turned on, exactly like choosing Quit from its menu.
running_pids() {
    pgrep -x "$APP_NAME" || true
}

if [[ -n "$(running_pids)" ]]; then
    echo "Asking the running ScreenGrade to quit…"
    for pid in $(running_pids); do
        kill -TERM "$pid" 2>/dev/null || true
    done
    for _ in $(seq 1 50); do
        [[ -z "$(running_pids)" ]] && break
        sleep 0.2
    done
    if [[ -n "$(running_pids)" ]]; then
        rm -rf "$STAGED_APP"
        echo "ScreenGrade is still running. Quit it from its menu-bar icon, then run ./install.sh again." >&2
        exit 1
    fi
fi

# Swap in the new copy, keeping the old one until the swap has succeeded.
rm -rf "$PREVIOUS_APP"
if [[ -d "$INSTALLED_APP" ]]; then
    mv "$INSTALLED_APP" "$PREVIOUS_APP"
fi
if ! mv "$STAGED_APP" "$INSTALLED_APP"; then
    [[ -d "$PREVIOUS_APP" ]] && mv "$PREVIOUS_APP" "$INSTALLED_APP"
    echo "Could not install the new copy; the previous ScreenGrade was kept." >&2
    exit 1
fi
rm -rf "$PREVIOUS_APP"

open "$INSTALLED_APP"
printf 'Installed and launched %s\n' "$INSTALLED_APP"
