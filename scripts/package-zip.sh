#!/usr/bin/env bash

# Build the app and pack it into the downloadable zip that ships in this
# repository. The zip holds the same ad-hoc signed bundle `install.sh` builds,
# so people without a toolchain can run the app without cloning or compiling.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="ScreenGrade"
APP_DIR="$ROOT_DIR/dist/$APP_NAME.app"
ZIP_PATH="$ROOT_DIR/$APP_NAME.zip"

"$ROOT_DIR/scripts/build-app.sh" release >/dev/null

test -d "$APP_DIR"
test -x "$APP_DIR/Contents/MacOS/$APP_NAME"
/usr/bin/codesign --verify --deep --strict "$APP_DIR"

# ditto keeps the code signature and symlinks intact; plain `zip` does not, and
# a broken signature makes the app unopenable on Apple silicon. This is the
# archive form Apple documents for submitting an app bundle. --sequesterRsrc is
# deliberately omitted: it adds a stray __MACOSX folder that confuses people
# unzipping with anything other than Finder, and this bundle carries no
# resource forks that would need it.
# Build and verify the archive beside the old one, and only replace the old
# one once the new one has passed. A failure leaves the last good zip intact.
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
NEW_ZIP="$WORK_DIR/$APP_NAME.zip"
/usr/bin/ditto -c -k --keepParent "$APP_DIR" "$NEW_ZIP"

# Unpack into a scratch directory and re-verify, so a corrupt archive is caught
# here rather than by the first person who downloads it.
VERIFY_DIR="$WORK_DIR/verify"
mkdir -p "$VERIFY_DIR"
/usr/bin/ditto -x -k "$NEW_ZIP" "$VERIFY_DIR"
/usr/bin/plutil -lint "$VERIFY_DIR/$APP_NAME.app/Contents/Info.plist" >/dev/null
/usr/bin/codesign --verify --deep --strict "$VERIFY_DIR/$APP_NAME.app"
test -x "$VERIFY_DIR/$APP_NAME.app/Contents/MacOS/$APP_NAME"

mv -f "$NEW_ZIP" "$ZIP_PATH"

VERSION="$(/usr/bin/defaults read "$APP_DIR/Contents/Info.plist" CFBundleShortVersionString)"
printf '%s (version %s, %s)\n' "$ZIP_PATH" "$VERSION" "$(du -h "$ZIP_PATH" | cut -f1 | tr -d ' ')"
