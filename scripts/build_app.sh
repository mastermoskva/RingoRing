#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> Generating assets (AppIcon.icns & hover sounds)..."
python3 scripts/generate_assets.py

echo "==> Building RingoRing (release)..."
swift build -c release

BIN_PATH=".build/release/LumaRing"
APP_DIR="build/RingoRing.app"
CONTENTS="$APP_DIR/Contents"

rm -rf "build/Luma Ring.app" "$APP_DIR"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"

cp "$BIN_PATH" "$CONTENTS/MacOS/RingoRing"
cp "Resources/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"

# Copy SwiftPM resource bundle + raw .caf / .png resources
if [ -d ".build/release/LumaRing_LumaRing.bundle" ]; then
    cp -R ".build/release/LumaRing_LumaRing.bundle" "$CONTENTS/Resources/"
fi
cp Sources/LumaRing/Resources/*.caf "$CONTENTS/Resources/" 2>/dev/null || true
cp Sources/LumaRing/Resources/*.png "$CONTENTS/Resources/" 2>/dev/null || true

cat > "$CONTENTS/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>ru</string>
    <key>CFBundleDisplayName</key>
    <string>RingoRing</string>
    <key>CFBundleExecutable</key>
    <string>RingoRing</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>app.ringoring.mac</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>RingoRing</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>RingoRing показывает текущий трек в Spotify или Музыке, переключает тёмную тему, наводит порядок в папке Finder и скрывает Dock в режиме фокуса.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

echo -n "APPL????" > "$CONTENTS/PkgInfo"

echo "==> Ad-hoc code signing RingoRing.app..."
codesign --force --deep --sign - --entitlements "Resources/LumaRing.entitlements" "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

echo "==> Built: $ROOT_DIR/$APP_DIR"
