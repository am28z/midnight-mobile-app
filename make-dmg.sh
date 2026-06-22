#!/bin/bash
# Build Mobile Toolkit.app from the SPM binary, bundle the mm toolkit so the app
# is fully self-contained, and package a distributable DMG.
set -euo pipefail
cd "$(dirname "$0")"

APP="Mobile Toolkit.app"
BIN="MidnightMobile"          # SPM product name (internal executable)
VOL="Mobile Toolkit"
DMG="MobileToolkit.dmg"

echo "▸ Building release binary…"
swift build -c release >/dev/null
BINPATH="$(swift build -c release --show-bin-path)/$BIN"

echo "▸ Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINPATH" "$APP/Contents/MacOS/$BIN"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Bundle the mm toolkit INTO the app so it works on any Mac with no separate install.
TOOLKIT_SRC=""
for c in "${MM_TOOLKIT:-}" "../midnight-mobile.zsh" "$HOME/.midnight-mobile.zsh"; do
    if [ -n "$c" ] && [ -f "$c" ]; then TOOLKIT_SRC="$c"; break; fi
done
if [ -n "$TOOLKIT_SRC" ]; then
    cp "$TOOLKIT_SRC" "$APP/Contents/Resources/midnight-mobile.zsh"
    echo "  bundled toolkit ← $TOOLKIT_SRC"
else
    echo "  WARNING: mm toolkit not found (set MM_TOOLKIT=/path). The app will fall back to ~/.midnight-mobile.zsh."
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Mobile Toolkit</string>
  <key>CFBundleDisplayName</key><string>Mobile Toolkit</string>
  <key>CFBundleIdentifier</key><string>dev.am28z.mobiletoolkit</string>
  <key>CFBundleExecutable</key><string>$BIN</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1</string>
  <key>CFBundleVersion</key><string>2</string>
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
