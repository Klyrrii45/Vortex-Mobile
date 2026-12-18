#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate
archive="$PWD/build/Vortex.xcarchive"
xcodebuild -project Vortex.xcodeproj -scheme Vortex -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$PWD/build/DerivedData" \
  -archivePath "$archive" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" archive

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/Payload"
app="$stage/Payload/Vortex.app"
ditto "$archive/Products/Applications/Vortex.app" "$app"
lipo "$app/Vortex" -verify_arch arm64
plutil -lint "$app/Info.plist"
test "$(plutil -extract UIBackgroundModes.0 raw -o - "$app/Info.plist")" = audio
plutil -extract NSMicrophoneUsageDescription raw -o - "$app/Info.plist"
plutil -extract UIApplicationSceneManifest xml1 -o - "$app/Info.plist"
test "$(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist")" = chat.vortex.mobile
test "$(plutil -extract CFBundleExecutable raw -o - "$app/Info.plist")" = Vortex
plutil -extract CFBundleShortVersionString raw -o - "$app/Info.plist"
plutil -extract MinimumOSVersion raw -o - "$app/Info.plist"
test -s "$app/Assets.car"
for key in VXnight VXlake VXmint VXaurora VXgold VXprism; do
  plutil -extract "CFBundleIcons.CFBundleAlternateIcons.$key" xml1 -o - "$app/Info.plist" >/dev/null
done
plutil -extract CFBundleIcons xml1 -o - "$app/Info.plist" >/dev/null
plutil -extract NSCameraUsageDescription raw -o - "$app/Info.plist" >/dev/null
plutil -extract NSPhotoLibraryUsageDescription raw -o - "$app/Info.plist" >/dev/null
plutil -lint "$archive/Info.plist"
ditto -c -k --norsrc --keepParent "$archive" build/Vortex-unsigned.xcarchive.zip
unzip -tq build/Vortex-unsigned.xcarchive.zip
ditto -c -k --norsrc --keepParent "$stage/Payload" build/Vortex-iOS-unsigned.ipa
unzip -tq build/Vortex-iOS-unsigned.ipa
