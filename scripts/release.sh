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
rm -rf dist && mkdir -p dist
scripts/make-dmg.sh "$APP" dist/DataPath.dmg

IDENTITY=$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=\(Developer ID Application:.*\)$/\1/p' | head -1)
codesign --timestamp -s "$IDENTITY" dist/DataPath.dmg

echo "== notarize dmg"
xcrun notarytool submit dist/DataPath.dmg --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple dist/DataPath.dmg
spctl --assess --type open --context context:primary-signature -v dist/DataPath.dmg

echo "done: dist/DataPath.dmg ($VERSION). Nothing was published. To publish:"
echo "  gh release create v$VERSION dist/DataPath.dmg --repo ismail61300/datapath --title \"DataPath $VERSION\" --notes \"...\""
