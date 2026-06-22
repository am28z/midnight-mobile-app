#!/bin/bash
# Build Midnight Mobile.app from the SPM binary and package a distributable DMG.
set -euo pipefail
cd "$(dirname "$0")"

APP="Midnight Mobile.app"
BIN="MidnightMobile"
VOL="Midnight Mobile"
DMG="MidnightMobile.dmg"

echo "▸ Building release binary…"
swift build -c release >/dev/null
BINPATH="$(swift build -c release --show-bin-path)/$BIN"

echo "▸ Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINPATH" "$APP/Contents/MacOS/$BIN"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Midnight Mobile</string>
  <key>CFBundleDisplayName</key><string>Midnight Mobile</string>
  <key>CFBundleIdentifier</key><string>dev.am28z.midnightmobile</string>
  <key>CFBundleExecutable</key><string>$BIN</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
</dict>
</plist>
PLIST

echo "▸ Ad-hoc code-signing…"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || echo "  (codesign skipped)"

echo "▸ Building ${DMG}…"
rm -rf dmg-staging "$DMG"
mkdir -p dmg-staging
cp -R "$APP" dmg-staging/
ln -s /Applications dmg-staging/Applications
hdiutil create -volname "$VOL" -srcfolder dmg-staging -ov -format UDZO "$DMG" >/dev/null
rm -rf dmg-staging

echo "✓ Done:"
echo "  App: $(pwd)/$APP"
echo "  DMG: $(pwd)/$DMG"
