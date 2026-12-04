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
LOCK_DIR="$INSTALL_DIR/.$APP_NAME.install.lock"
CURRENT_UID="$(id -u)"

if ! xcrun --find swift >/dev/null 2>&1; then
    echo "Xcode Command Line Tools are required. Install them with: xcode-select --install" >&2
    exit 1
fi

mkdir -p "$INSTALL_DIR"

# Serialize concurrent installs per user so two runs never fight over staging
# or backup copies. Recover automatically if a previous installer died.
acquire_install_lock() {
    if mkdir "$LOCK_DIR" 2>/dev/null; then
        printf '%s\n' "$$" > "$LOCK_DIR/pid"
        return 0
    fi
    if [[ -f "$LOCK_DIR/pid" ]]; then
        local holder_pid
        holder_pid="$(cat "$LOCK_DIR/pid" 2>/dev/null || true)"
        if [[ -n "$holder_pid" ]] && ! kill -0 "$holder_pid" 2>/dev/null; then
            rm -rf "$LOCK_DIR"
            if mkdir "$LOCK_DIR" 2>/dev/null; then
                printf '%s\n' "$$" > "$LOCK_DIR/pid"
                return 0
            fi
        fi
    fi
    echo "Another ScreenGrade install appears to be in progress ($LOCK_DIR). Wait for it to finish and try again." >&2
    exit 1
}

STAGED_DIR=""
cleanup() {
    if [[ -n "$STAGED_DIR" && -d "$STAGED_DIR" ]]; then
        rm -rf "$STAGED_DIR"
    fi
    rm -rf "$LOCK_DIR"
}

acquire_install_lock
trap cleanup EXIT

# Recover from a previously interrupted swap before touching anything.
if [[ ! -d "$INSTALLED_APP" ]]; then
    for leftover in "$INSTALL_DIR/.$APP_NAME.previous."*; do
        if [[ -d "$leftover" ]]; then
            echo "Recovering previous ScreenGrade installation from interrupted update…"
            mv "$leftover" "$INSTALLED_APP"
            break
        fi
    done
fi

if [[ -d "/Applications/$APP_NAME.app" ]]; then
    echo "Note: /Applications/$APP_NAME.app also exists. Consider removing it so Spotlight and Login Items only see $INSTALLED_APP." >&2
fi

"$ROOT_DIR/scripts/build-app.sh" release

test -d "$SOURCE_APP"
test -x "$SOURCE_APP/Contents/MacOS/$APP_NAME"

# Stage and verify the new copy in a unique directory first, so a failed copy
# never costs the working installation.
STAGED_DIR="$(mktemp -d "$INSTALL_DIR/.$APP_NAME.installing.XXXXXX")"
STAGED_APP="$STAGED_DIR/$APP_NAME.app"
/usr/bin/ditto "$SOURCE_APP" "$STAGED_APP"
# This affects only the bundle just built locally from this checkout; it never
# disables Gatekeeper or changes quarantine for unrelated files.
xattr -dr com.apple.quarantine "$STAGED_APP" 2>/dev/null || true
/usr/bin/plutil -lint "$STAGED_APP/Contents/Info.plist" >/dev/null
/usr/bin/codesign --verify --deep --strict "$STAGED_APP"
test -x "$STAGED_APP/Contents/MacOS/$APP_NAME"

# Match only THIS user's ScreenGrade app bundle processes (never another user's
# session or an unrelated binary sharing the name).
running_pids() {
    local pid comm
    for pid in $(pgrep -u "$CURRENT_UID" -x "$APP_NAME" 2>/dev/null || true); do
        comm="$(ps -o comm= -p "$pid" 2>/dev/null || true)"
        case "$comm" in
            *"/$APP_NAME.app/Contents/MacOS/$APP_NAME"|"$APP_NAME")
                printf '%s\n' "$pid"
                ;;
        esac
    done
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
        echo "ScreenGrade is still running. Quit it from its menu-bar icon, then run ./install.sh again." >&2
        exit 1
    fi
fi

# Swap in the new copy using a unique backup path, and keep the previous copy
# until final post-swap verification succeeds.
PREVIOUS_APP="$INSTALL_DIR/.$APP_NAME.previous.$$"
if [[ -d "$INSTALLED_APP" ]]; then
    mv "$INSTALLED_APP" "$PREVIOUS_APP"
fi

rollback_install() {
    rm -rf "$INSTALLED_APP" 2>/dev/null || true
    if [[ -d "$PREVIOUS_APP" ]]; then
        mv "$PREVIOUS_APP" "$INSTALLED_APP" 2>/dev/null || true
    fi
}

if ! mv "$STAGED_APP" "$INSTALLED_APP"; then
    rollback_install
    echo "Could not install the new copy; the previous ScreenGrade was kept." >&2
    exit 1
fi

# Verify the installed copy in its final location before discarding the backup.
if ! (
    /usr/bin/plutil -lint "$INSTALLED_APP/Contents/Info.plist" >/dev/null &&
    /usr/bin/codesign --verify --deep --strict "$INSTALLED_APP" &&
    test -x "$INSTALLED_APP/Contents/MacOS/$APP_NAME"
); then
    rollback_install
    echo "Installed copy failed post-swap verification; the previous ScreenGrade was restored." >&2
    exit 1
fi

rm -rf "$PREVIOUS_APP"

open "$INSTALLED_APP"
printf 'Installed %s and requested launch\n' "$INSTALLED_APP"
