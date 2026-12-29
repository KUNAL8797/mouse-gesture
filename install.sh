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
mkdir -p "$BUILD_APP/Contents/MacOS" "$BUILD_APP/Contents/Resources"

swiftc -O -target "$TARGET" -sdk "$SDK_PATH" \
  "$SCRIPT_DIR/main.swift" \
  -o "$BUILD_APP/Contents/MacOS/MouseGesture"

cp "$SCRIPT_DIR/Info.plist" "$BUILD_APP/Contents/Info.plist"
cp "$SCRIPT_DIR/assets/AppIcon.icns" "$BUILD_APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$BUILD_APP/Contents/PkgInfo"

codesign --force --sign - --identifier com.local.mousegesture "$BUILD_APP"

echo "Installing to $INSTALL_PATH..."
pkill -x MouseGesture 2>/dev/null || true
rm -rf "$INSTALL_PATH"
cp -R "$BUILD_APP" "$INSTALL_PATH"

LAUNCH_AGENT_DIR="$HOME/Library/LaunchAgents"
LAUNCH_AGENT_PLIST="$LAUNCH_AGENT_DIR/com.local.mousegesture.plist"
mkdir -p "$LAUNCH_AGENT_DIR"
cat > "$LAUNCH_AGENT_PLIST" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>com.local.mousegesture</string>
	<key>ProgramArguments</key>
	<array>
		<string>/Applications/MouseGesture.app/Contents/MacOS/MouseGesture</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
</dict>
</plist>
PLIST

echo "Enabling auto-start at login via LaunchAgent..."
launchctl unload "$LAUNCH_AGENT_PLIST" 2>/dev/null || true
launchctl load -w "$LAUNCH_AGENT_PLIST"

echo ""
echo "Done! Grant Accessibility permission to /Applications/MouseGesture.app:"
echo "  System Settings -> Privacy & Security -> Accessibility (or System & App Protection Override)"
