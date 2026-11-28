#!/bin/bash
# Builds a Release Lede.app, signs it ad hoc (no Apple Developer account needed) and zips it
# for a GitHub release: build/release/Lede-<version>.zip.
# Usage: scripts/release.sh
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate
xcodebuild -project Lede.xcodeproj -scheme Lede -configuration Release \
  -destination 'platform=macOS' -derivedDataPath build/ReleaseData \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
  clean build

app=build/ReleaseData/Build/Products/Release/Lede.app
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
codesign --verify --deep --strict "$app"

mkdir -p build/release
zip="build/release/Lede-$version.zip"
rm -f "$zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
shasum -a 256 "$zip"
echo "$zip"
