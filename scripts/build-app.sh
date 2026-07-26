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

# SwiftPM writes target resources beside the executable. Preserve standard
# bundles; normalize flat bundles so codesign accepts them inside an .app.
while IFS= read -r -d '' source_bundle; do
    bundle_name="$(basename "$source_bundle")"
    destination_bundle="$RESOURCES_DIR/$bundle_name"
    cp -R "$source_bundle" "$destination_bundle"

    if [[ ! -f "$destination_bundle/Contents/Info.plist" ]]; then
        mkdir -p "$destination_bundle/Contents/Resources"
        find "$destination_bundle" -mindepth 1 -maxdepth 1 ! -name Contents -exec mv {} "$destination_bundle/Contents/Resources/" \;
        cat >"$destination_bundle/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleIdentifier</key><string>local.ravitejakarra.ScreenGrade.${bundle_name%.bundle}</string>
    <key>CFBundleName</key><string>${bundle_name%.bundle}</string>
    <key>CFBundlePackageType</key><string>BNDL</string>
</dict></plist>
PLIST
    fi

    /usr/bin/codesign --force --sign - --timestamp=none "$destination_bundle"
done < <(find "$BIN_DIR" -maxdepth 1 -type d -name "${APP_NAME}_*.bundle" -print0)

/usr/bin/plutil -lint "$CONTENTS_DIR/Info.plist"
/usr/bin/codesign --force --sign - --timestamp=none "$APP_DIR"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$APP_DIR"
test -x "$CONTENTS_DIR/MacOS/$APP_NAME"

echo "$APP_DIR"
