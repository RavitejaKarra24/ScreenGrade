#!/usr/bin/env bash

# Assemble a locally built, ad-hoc signed app bundle. This is deliberately a
# source-distribution build: it does not need a Developer ID or notarization.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="ScreenGrade"
CONFIGURATION="release"
UNIVERSAL="${BUILD_UNIVERSAL:-0}"

for arg in "$@"; do
    case "$arg" in
        debug|release)
            CONFIGURATION="$arg"
            ;;
        --universal)
            UNIVERSAL=1
            ;;
        *)
            echo "Usage: $0 [debug|release] [--universal]" >&2
            exit 64
            ;;
    esac
done

if ! xcrun --find swift >/dev/null 2>&1; then
    echo "Xcode Command Line Tools are required. Install them with: xcode-select --install" >&2
    exit 1
fi

cd "$ROOT_DIR"

base_build_args=(-c "$CONFIGURATION" --product "$APP_NAME")
if [[ "${SCREENGRADE_SWIFT_BUILD_SYSTEM:-}" != "native" ]] && swift build --help 2>/dev/null | grep -q "swiftbuild"; then
    base_build_args=(--build-system swiftbuild "${base_build_args[@]}")
fi

DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
mkdir -p "$DIST_DIR"
STAGED_DIR="$(mktemp -d "$DIST_DIR/.$APP_NAME.building.XXXXXX")"
trap 'rm -rf "$STAGED_DIR"' EXIT

STAGED_APP="$STAGED_DIR/$APP_NAME.app"
CONTENTS_DIR="$STAGED_APP/Contents"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
mkdir -p "$CONTENTS_DIR/MacOS" "$RESOURCES_DIR"

if [[ "$UNIVERSAL" == "1" ]]; then
    if swift build "${base_build_args[@]}" --arch arm64 --arch x86_64; then
        BIN_DIR="$(swift build "${base_build_args[@]}" --arch arm64 --arch x86_64 --show-bin-path)"
        cp -p "$BIN_DIR/$APP_NAME" "$CONTENTS_DIR/MacOS/$APP_NAME"
    else
        # Fallback for SwiftPM versions where multi-arch build must be lipo'd explicitly.
        swift build "${base_build_args[@]}" --arch arm64
        ARM_BIN="$(swift build "${base_build_args[@]}" --arch arm64 --show-bin-path)/$APP_NAME"
        swift build "${base_build_args[@]}" --arch x86_64
        X64_BIN="$(swift build "${base_build_args[@]}" --arch x86_64 --show-bin-path)/$APP_NAME"
        /usr/bin/lipo -create "$ARM_BIN" "$X64_BIN" -output "$CONTENTS_DIR/MacOS/$APP_NAME"
    fi
else
    swift build "${base_build_args[@]}"
    BIN_DIR="$(swift build "${base_build_args[@]}" --show-bin-path)"
    cp -p "$BIN_DIR/$APP_NAME" "$CONTENTS_DIR/MacOS/$APP_NAME"
fi

cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

# Tie every build to its source, so "which version are you on?" has an answer.
if git -C "$ROOT_DIR" rev-parse HEAD >/dev/null 2>&1; then
    BUILD_NUM="${BUILD_NUMBER:-$(git -C "$ROOT_DIR" rev-list --count HEAD)}"
    REVISION="$(git -C "$ROOT_DIR" rev-parse --short HEAD)"
    if [[ -n "$(git -C "$ROOT_DIR" status --porcelain -- Sources Resources Package.swift scripts install.sh)" ]]; then
        REVISION="$REVISION-modified"
    fi
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUM" "$CONTENTS_DIR/Info.plist"
    /usr/libexec/PlistBuddy -c "Add :ScreenGradeSourceRevision string $REVISION" "$CONTENTS_DIR/Info.plist"
fi

if [[ "$UNIVERSAL" == "1" ]]; then
    ARCHS="$(/usr/bin/lipo -archs "$CONTENTS_DIR/MacOS/$APP_NAME")"
    case " $ARCHS " in
        *" arm64 "* ) ;;
        * ) echo "Expected arm64 slice in universal binary, got: $ARCHS" >&2; exit 1 ;;
    esac
    case " $ARCHS " in
        *" x86_64 "* ) ;;
        * ) echo "Expected x86_64 slice in universal binary, got: $ARCHS" >&2; exit 1 ;;
    esac
fi

/usr/bin/plutil -lint "$CONTENTS_DIR/Info.plist"
/usr/bin/codesign --force --sign - --timestamp=none "$STAGED_APP"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$STAGED_APP"
test -x "$CONTENTS_DIR/MacOS/$APP_NAME"

# Replace the previous local bundle only after signing and verification pass.
PREVIOUS_APP="$DIST_DIR/.$APP_NAME.previous.$$"
rm -rf "$PREVIOUS_APP"
if [[ -d "$APP_DIR" ]]; then
    mv "$APP_DIR" "$PREVIOUS_APP"
fi
if ! mv "$STAGED_APP" "$APP_DIR"; then
    if [[ -d "$PREVIOUS_APP" ]]; then
        mv "$PREVIOUS_APP" "$APP_DIR" || true
    fi
    echo "Could not move verified app into $APP_DIR" >&2
    exit 1
fi
rm -rf "$PREVIOUS_APP"

echo "$APP_DIR"
