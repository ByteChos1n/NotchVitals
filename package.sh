#!/bin/sh
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
root="$stage/image"
APP_DEST="$root" sh build.sh
app="$root/NotchVitals.app"
codesign --verify --strict "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
ln -s /Applications "$root/Applications"
mkdir -p build
cd build
file="NotchVitals-$version-arm64.dmg"
hdiutil create -ov -volname "NotchVitals $version" -srcfolder "$root" -format UDZO "$file"
hdiutil verify "$file"
shasum -a 256 "$file" > "$file.sha256"
