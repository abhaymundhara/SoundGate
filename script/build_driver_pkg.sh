#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRIVER_SRC="$ROOT_DIR/DriverKit/SoundGateHAL"
BUILD_DIR="$ROOT_DIR/.build/driver"
PAYLOAD_DIR="$BUILD_DIR/payload"
DRIVER_BUNDLE="$PAYLOAD_DIR/Library/Audio/Plug-Ins/HAL/SoundGate.driver"
PKG_PATH="$ROOT_DIR/DriverKit/SoundGateDriver.pkg"

rm -rf "$BUILD_DIR" "$PKG_PATH"
mkdir -p "$DRIVER_BUNDLE/Contents/MacOS" "$DRIVER_BUNDLE/Contents/Resources"

cc -fvisibility=hidden -bundle \
  -framework CoreAudio \
  -framework CoreFoundation \
  "$DRIVER_SRC/SoundGateHAL.c" \
  -o "$DRIVER_BUNDLE/Contents/MacOS/SoundGateHAL"

cp "$DRIVER_SRC/Info.plist" "$DRIVER_BUNDLE/Contents/Info.plist"
/usr/bin/codesign --force --sign - "$DRIVER_BUNDLE"
/usr/bin/xattr -cr "$PAYLOAD_DIR" >/dev/null 2>&1 || true
/usr/bin/find "$PAYLOAD_DIR" -name '._*' -delete

chmod +x "$ROOT_DIR/DriverKit/Scripts/postinstall"
COPYFILE_DISABLE=1 /usr/bin/pkgbuild \
  --identifier com.soundgate.driver.pkg \
  --version 0.1.0 \
  --root "$PAYLOAD_DIR" \
  --scripts "$ROOT_DIR/DriverKit/Scripts" \
  "$PKG_PATH"

echo "$PKG_PATH"
