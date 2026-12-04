#!/usr/bin/env bash

# Build a universal (Apple silicon + Intel) ad-hoc signed app bundle and pack it
# into the downloadable zip. People without a toolchain can run the app without
# cloning or compiling.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="ScreenGrade"
APP_DIR="$ROOT_DIR/dist/$APP_NAME.app"
ZIP_PATH="$ROOT_DIR/$APP_NAME.zip"

"$ROOT_DIR/scripts/build-app.sh" release --universal >/dev/null

test -d "$APP_DIR"
test -x "$APP_DIR/Contents/MacOS/$APP_NAME"
/usr/bin/codesign --verify --deep --strict "$APP_DIR"

EXPECTED_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT_DIR/Resources/Info.plist")"

# Build and verify the archive on the same filesystem as ZIP_PATH so the final
# `mv -f` is an atomic rename and a failure always leaves the last good zip intact.
WORK_DIR="$(mktemp -d "$ROOT_DIR/.package-zip.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT
NEW_ZIP="$WORK_DIR/$APP_NAME.zip"

# ditto keeps the code signature and symlinks intact; plain `zip` does not, and
# a broken signature makes the app unopenable on Apple silicon.
/usr/bin/ditto -c -k --keepParent "$APP_DIR" "$NEW_ZIP"

# Unpack into a scratch directory and verify every release invariant before
# replacing the archive.
VERIFY_DIR="$WORK_DIR/verify"
mkdir -p "$VERIFY_DIR"
/usr/bin/ditto -x -k "$NEW_ZIP" "$VERIFY_DIR"
EXTRACTED_APP="$VERIFY_DIR/$APP_NAME.app"
EXTRACTED_BIN="$EXTRACTED_APP/Contents/MacOS/$APP_NAME"

/usr/bin/plutil -lint "$EXTRACTED_APP/Contents/Info.plist" >/dev/null
/usr/bin/codesign --verify --deep --strict "$EXTRACTED_APP"
test -x "$EXTRACTED_BIN"

ARCHS="$(/usr/bin/lipo -archs "$EXTRACTED_BIN")"
case " $ARCHS " in
    *" arm64 "* ) ;;
    * ) echo "Extracted archive is missing arm64 slice: $ARCHS" >&2; exit 1 ;;
esac
case " $ARCHS " in
    *" x86_64 "* ) ;;
    * ) echo "Extracted archive is missing x86_64 slice: $ARCHS" >&2; exit 1 ;;
esac

PACKED_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$EXTRACTED_APP/Contents/Info.plist")"
if [[ "$PACKED_VERSION" != "$EXPECTED_VERSION" ]]; then
    echo "Version mismatch: Info.plist has $EXPECTED_VERSION but archive has $PACKED_VERSION" >&2
    exit 1
fi

mv -f "$NEW_ZIP" "$ZIP_PATH"

printf '%s (version %s, archs: %s, %s)\n' "$ZIP_PATH" "$PACKED_VERSION" "$ARCHS" "$(du -h "$ZIP_PATH" | cut -f1 | tr -d ' ')"
