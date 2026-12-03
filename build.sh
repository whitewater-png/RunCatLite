#!/bin/bash
# RunCatLite ビルドスクリプト（Xcode 不要 / CommandLineTools のみで動く）
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="RunCatLite"
BUNDLE="build/${APP_NAME}.app"
# Info.plist の LSMinimumSystemVersion と揃えること
MIN_MACOS="13.0"

rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"

echo "==> compiling (arm64-apple-macos${MIN_MACOS})"
swiftc -O main.swift Monitor.swift SparklineView.swift \
    -target "arm64-apple-macos${MIN_MACOS}" \
    -o "$BUNDLE/Contents/MacOS/${APP_NAME}" \
    -framework AppKit -framework QuartzCore -framework ServiceManagement -framework IOKit

echo "==> bundling resources"
cp Assets/*.png "$BUNDLE/Contents/Resources/"
cp Info.plist "$BUNDLE/Contents/Info.plist"

echo "==> signing (ad-hoc)"
codesign --force --sign - "$BUNDLE" >/dev/null

echo "==> done: $BUNDLE"
du -sh "$BUNDLE"
otool -l "$BUNDLE/Contents/MacOS/${APP_NAME}" | awk '/LC_BUILD_VERSION/{f=1} f&&/minos/{print "    minos:", $2; exit}'
