#!/bin/bash
# /Applications に入れ替える（稼働中でも安全に置き換える）
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="RunCatLite"
SRC="build/${APP_NAME}.app"
DEST="/Applications/${APP_NAME}.app"

[ -d "$SRC" ] || { echo "先に ./build.sh を実行してください"; exit 1; }

echo "==> stopping running instance"
pkill -f "${DEST}/Contents/MacOS/${APP_NAME}" 2>/dev/null || true
sleep 1

echo "==> replacing bundle"
rm -rf "$DEST"
ditto "$SRC" "$DEST"          # cp -R と違い中身をきれいに置き換える
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

echo "==> launching"
open "$DEST"

echo "==> done: $DEST"
