#!/usr/bin/env bash
set -euo pipefail

APP_NAME="SoundGate"
PRODUCT_NAME="SoundGate"
BUNDLE_ID="com.soundgate.app"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
EXECUTABLE_PATH="$APP_BUNDLE/Contents/MacOS/$APP_NAME"

VERIFY=0
STREAM_LOGS=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --verify) VERIFY=1 ;;
    --logs|--telemetry) STREAM_LOGS=1 ;;
    --debug) echo "--debug is not configured for this SwiftPM app yet."; exit 2 ;;
    *) echo "Unknown argument: $1"; exit 2 ;;
  esac
  shift
done

cd "$ROOT_DIR"

/usr/bin/pkill -x "$APP_NAME" >/dev/null 2>&1 || true
/usr/bin/swift build --product "$PRODUCT_NAME"

BUILD_BIN="$(/usr/bin/swift build --show-bin-path)/$PRODUCT_NAME"
/bin/rm -rf "$APP_BUNDLE"
/bin/mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
/bin/cp "$BUILD_BIN" "$EXECUTABLE_PATH"
/bin/chmod +x "$EXECUTABLE_PATH"
if [[ -d "$ROOT_DIR/DriverKit" ]]; then
  /bin/cp -R "$ROOT_DIR/DriverKit" "$APP_BUNDLE/Contents/Resources/DriverKit"
fi

/bin/cat > "$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSAudioCaptureUsageDescription</key>
  <string>SoundGate needs audio capture access to control volume and routing for individual applications.</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>SoundGate needs audio access to create per-application CoreAudio process taps.</string>
</dict>
</plist>
PLIST

/usr/bin/open -n "$APP_BUNDLE"

if [[ "$VERIFY" -eq 1 ]]; then
  for _ in {1..20}; do
    if /usr/bin/pgrep -x "$APP_NAME" >/dev/null; then
      echo "$APP_NAME launched."
      exit 0
    fi
    /bin/sleep 0.25
  done
  echo "$APP_NAME did not appear in the process table." >&2
  exit 1
fi

if [[ "$STREAM_LOGS" -eq 1 ]]; then
  /usr/bin/log stream --style compact --predicate "process == '$APP_NAME'"
fi
