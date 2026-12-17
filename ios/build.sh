#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate
xcodebuild -project Vortex.xcodeproj -scheme Vortex -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$PWD/build/DerivedData" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/Payload"
app="$stage/Payload/Vortex.app"
ditto build/DerivedData/Build/Products/Release-iphoneos/Vortex.app "$app"
lipo "$app/Vortex" -verify_arch arm64
plutil -lint "$app/Info.plist"
plutil -extract NSMicrophoneUsageDescription raw -o - "$app/Info.plist"
plutil -extract UIApplicationSceneManifest xml1 -o - "$app/Info.plist"
test "$(plutil -extract CFBundleIdentifier raw -o - "$app/Info.plist")" = chat.vortex.mobile
test "$(plutil -extract CFBundleExecutable raw -o - "$app/Info.plist")" = Vortex
ditto -c -k --norsrc --keepParent "$stage/Payload" build/Vortex-iOS-unsigned.ipa
unzip -tq build/Vortex-iOS-unsigned.ipa
