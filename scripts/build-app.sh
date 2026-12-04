#!/usr/bin/env bash

# Assemble a locally built, ad-hoc signed app bundle. This is deliberately a
# source-distribution build: it does not need a Developer ID or notarization.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIGURATION="${1:-release}"
APP_NAME="ScreenGrade"

case "$CONFIGURATION" in
    debug|release) ;;
    *)
        echo "Usage: $0 [debug|release]" >&2
        exit 64
        ;;
esac

if ! xcrun --find swift >/dev/null 2>&1; then
    echo "Xcode Command Line Tools are required. Install them with: xcode-select --install" >&2
    exit 1
fi

cd "$ROOT_DIR"

build_args=(-c "$CONFIGURATION")
if swift build --help 2>/dev/null | grep -q "swiftbuild"; then
    build_args=(--build-system swiftbuild "${build_args[@]}")
fi

swift build "${build_args[@]}"
BIN_DIR="$(swift build "${build_args[@]}" --show-bin-path)"

APP_DIR="$ROOT_DIR/dist/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$CONTENTS_DIR/MacOS" "$RESOURCES_DIR"
cp -p "$BIN_DIR/$APP_NAME" "$CONTENTS_DIR/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

# Tie every build to its source, so "which version are you on?" has an answer.
if git -C "$ROOT_DIR" rev-parse HEAD >/dev/null 2>&1; then
    BUILD_NUMBER="$(git -C "$ROOT_DIR" rev-list --count HEAD)"
    REVISION="$(git -C "$ROOT_DIR" rev-parse --short HEAD)"
    if [[ -n "$(git -C "$ROOT_DIR" status --porcelain -- Sources Resources Package.swift)" ]]; then
        REVISION="$REVISION-modified"
    fi
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$CONTENTS_DIR/Info.plist"
    /usr/libexec/PlistBuddy -c "Add :ScreenGradeSourceRevision string $REVISION" "$CONTENTS_DIR/Info.plist"
fi

/usr/bin/plutil -lint "$CONTENTS_DIR/Info.plist"
/usr/bin/codesign --force --sign - --timestamp=none "$APP_DIR"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$APP_DIR"
test -x "$CONTENTS_DIR/MacOS/$APP_NAME"

echo "$APP_DIR"
