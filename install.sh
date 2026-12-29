#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="MouseGesture.app"
BUILD_APP="$SCRIPT_DIR/build/$APP_NAME"
INSTALL_PATH="/Applications/$APP_NAME"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "Error: swiftc not found. Install Xcode Command Line Tools first:"
  echo "  xcode-select --install"
  exit 1
fi

ARCH="$(uname -m)"
if [[ "$ARCH" == "arm64" ]]; then
  TARGET="arm64-apple-macosx13.0"
else
  TARGET="x86_64-apple-macosx13.0"
fi

SDK_PATH="$(xcrun --show-sdk-path --sdk macosx)"

echo "Building $APP_NAME for $TARGET..."
rm -rf "$BUILD_APP"
mkdir -p "$BUILD_APP/Contents/MacOS"

swiftc -O -target "$TARGET" -sdk "$SDK_PATH" \
  "$SCRIPT_DIR/main.swift" \
  -o "$BUILD_APP/Contents/MacOS/MouseGesture"

cp "$SCRIPT_DIR/Info.plist" "$BUILD_APP/Contents/Info.plist"
printf 'APPL????' > "$BUILD_APP/Contents/PkgInfo"

codesign --force --sign - --identifier com.local.mousegesture "$BUILD_APP"

echo "Installing to $INSTALL_PATH..."
pkill -x MouseGesture 2>/dev/null || true
rm -rf "$INSTALL_PATH"
cp -R "$BUILD_APP" "$INSTALL_PATH"

echo "Launching $APP_NAME..."
open "$INSTALL_PATH"

echo ""
echo "Done! Grant Accessibility permission to /Applications/MouseGesture.app:"
echo "  System Settings -> Privacy & Security -> Accessibility (or System & App Protection Override)"
