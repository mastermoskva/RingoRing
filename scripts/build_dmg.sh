#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

APP_DIR="build/RingoRing.app"
DMG_OUT="build/RingoRing.dmg"

if [ ! -d "$APP_DIR" ]; then
    echo "RingoRing.app not found — building first..."
    ./scripts/build_app.sh
fi

STAGING="$(mktemp -d /tmp/ringoring_dmg_stage.XXXXXX)"
trap 'rm -rf "$STAGING"' EXIT

cp -R "$APP_DIR" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

rm -f "build/Luma-Ring.dmg" "$DMG_OUT"
hdiutil create \
    -volname "RingoRing" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    "$DMG_OUT"

echo "==> Created DMG: $ROOT_DIR/$DMG_OUT"
