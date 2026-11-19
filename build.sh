#!/bin/zsh
# ./build.sh            build/Lorewright.app
# ./build.sh install    build and copy to /Applications
# ./build.sh release    also zip + dmg in build/
# ./build.sh publish    release + push to GitHub + GitHub release (installed copies update themselves). Bump VERSION first.
set -e
cd "$(dirname "$0")"
VERSION="$(tr -d ' \n' < VERSION)"
swift build -c release
APP=build/Lorewright.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Lorewright "$APP/Contents/MacOS/Lorewright"
cp -R Resources/Knowledge "$APP/Contents/Resources/Knowledge"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Lorewright</string>
  <key>CFBundleDisplayName</key><string>Lorewright</string>
  <key>CFBundleIdentifier</key><string>app.lorewright.planner</string>
  <key>CFBundleExecutable</key><string>Lorewright</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"

MODE="${1:-local}"
if [[ "$MODE" == "release" || "$MODE" == "publish" ]]; then
  ZIP="build/Lorewright-$VERSION.zip"; DMG="build/Lorewright-$VERSION.dmg"
  rm -f "$ZIP" "$DMG"
  ditto -c -k --keepParent "$APP" "$ZIP"
  STAGE=$(mktemp -d); cp -R "$APP" "$STAGE/"; ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "Lorewright $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
  rm -rf "$STAGE"
  echo "Release files: $ZIP  $DMG"
fi
if [[ "$MODE" == "install" ]]; then
  pkill -x Lorewright 2>/dev/null || true; sleep 1
  rm -rf /Applications/Lorewright.app && cp -R "$APP" /Applications/Lorewright.app
  xattr -dr com.apple.quarantine /Applications/Lorewright.app 2>/dev/null || true
  echo "Installed /Applications/Lorewright.app"
fi
if [[ "$MODE" == "publish" ]]; then ./publish.sh; fi
