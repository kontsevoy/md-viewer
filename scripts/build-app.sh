#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MDViewer"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONFIG="${1:-release}"

echo "Building $APP_NAME ($CONFIG)..."
cd "$ROOT_DIR"
swift build -c "$CONFIG"

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

# Ad-hoc sign so macOS Launch Services and Gatekeeper handle the bundle cleanly
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "Created app bundle: $APP_BUNDLE"

if [[ "${2:-}" == "--install" ]] || [[ "${1:-}" == "--install" ]]; then
    TARGET="/Applications/$APP_NAME.app"
    echo "Installing to $TARGET..."
    rm -rf "$TARGET"
    cp -R "$APP_BUNDLE" "$TARGET"
    codesign --force --deep --sign - "$TARGET" >/dev/null 2>&1 || true

    LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    if [[ -x "$LSREGISTER" ]]; then
        "$LSREGISTER" -f "$TARGET"
    fi
    echo "Installed $TARGET and registered with Launch Services."
    echo "Tip: Open MDViewer and choose MDViewer → 'Set as Default for .md Files' (or Finder Get Info → Open with → Change All) to make Finder open all .md files automatically."
fi
