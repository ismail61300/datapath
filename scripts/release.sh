#!/bin/bash
# Builds a Developer ID signed, notarized dist/DataPath.dmg. Does NOT publish anything.
#   scripts/release.sh
# Before running: bump MARKETING_VERSION and CURRENT_PROJECT_VERSION in project.yml
# (a changed system extension needs a higher CURRENT_PROJECT_VERSION, or macOS keeps the old one).
# Needs Xcode signed in to team 95ZCZ29FUS and the notarytool keychain profile $NOTARY_PROFILE
# (default "soundpath-notary", shared with CoPi and SoundPath). See docs/SIGNING.md.
set -euo pipefail
cd "$(dirname "$0")/.."

NOTARY_PROFILE="${NOTARY_PROFILE:-soundpath-notary}"
TEAM=95ZCZ29FUS

echo "== project"
xcodegen generate
VERSION=$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)"/\1/p' project.yml | head -1)
mkdir -p build
if [ ! -f build/export.plist ]; then
  cat > build/export.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
</dict>
</plist>
PLIST
fi

echo "== archive and export"
rm -rf build/DataPath.xcarchive build/export
xcodebuild -project DataPath.xcodeproj -scheme DataPath -configuration Release \
  -archivePath build/DataPath.xcarchive -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/DataPath.xcarchive \
  -exportPath build/export -exportOptionsPlist build/export.plist -allowProvisioningUpdates
APP=build/export/DataPath.app

echo "== notarize app"
ditto -c -k --keepParent "$APP" build/export/DataPath.zip
xcrun notarytool submit build/export/DataPath.zip --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
spctl -a -vv "$APP"

echo "== dmg"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
rm -rf dist && mkdir -p dist "$WORK/dmg"
ditto "$APP" "$WORK/dmg/DataPath.app"
ln -s /Applications "$WORK/dmg/Applications"
# Window layout is stored in the volume's .DS_Store: big icons, DataPath left, Applications right.
hdiutil create -volname DataPath -srcfolder "$WORK/dmg" -ov -format UDRW "$WORK/rw.dmg" >/dev/null
VOLUME=$(hdiutil attach -readwrite -noverify -noautoopen "$WORK/rw.dmg" | sed -n 's|.*\(/Volumes/.*\)$|\1|p' | head -1)
osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$(basename "$VOLUME")"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    try
      set pathbar visible of container window to false
    end try
    set bounds of container window to {585, 427, 1125, 679}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 128
    set text size of opts to 13
    set position of item "DataPath.app" of container window to {140, 100}
    set position of item "Applications" of container window to {400, 100}
    update without registering applications
    close
    -- Finder writes .DS_Store lazily: reopen and wait so the layout is on disk before detaching.
    delay 2
    open
    delay 2
    close
  end tell
end tell
APPLESCRIPT
sleep 2
sync
hdiutil detach "$VOLUME" >/dev/null
# Remove .fseventsd (made by opening the volume in Finder) on a mount Finder doesn't see.
VOLUME=$(hdiutil attach -readwrite -noverify -noautoopen -nobrowse "$WORK/rw.dmg" | sed -n 's|.*\(/Volumes/.*\)$|\1|p' | head -1)
rm -rf "$VOLUME/.fseventsd"
hdiutil detach "$VOLUME" >/dev/null
hdiutil convert "$WORK/rw.dmg" -format UDZO -o dist/DataPath.dmg >/dev/null

IDENTITY=$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=\(Developer ID Application:.*\)$/\1/p' | head -1)
codesign --timestamp -s "$IDENTITY" dist/DataPath.dmg

echo "== notarize dmg"
xcrun notarytool submit dist/DataPath.dmg --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple dist/DataPath.dmg
spctl --assess --type open --context context:primary-signature -v dist/DataPath.dmg

echo "done: dist/DataPath.dmg ($VERSION). Nothing was published. To publish:"
echo "  gh release create v$VERSION dist/DataPath.dmg --repo ismail61300/datapath --title \"DataPath $VERSION\" --notes \"...\""
