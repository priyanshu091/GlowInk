#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

Scripts/build-app.sh
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' GlowInk.app/Contents/Info.plist)
arch=$(lipo -archs GlowInk.app/Contents/MacOS/GlowInk)
name="GlowInk-$version-macOS-$arch"
out="$PWD/dist"
mkdir -p "$out"
stage=$(mktemp -d "$PWD/.build/release.XXXXXX")
trap 'rm -R "$stage"' EXIT
ditto -c -k --sequesterRsrc --keepParent GlowInk.app "$stage/$name.zip"
mv "$stage/$name.zip" "$out/$name.zip"
ditto GlowInk.app "$stage/GlowInk.app"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -volname "GlowInk $version" -srcfolder "$stage" -format UDZO "$out/$name.dmg"
(cd "$out" && LC_ALL=C shasum -a 256 "$name.zip" "$name.dmg" > SHA256SUMS.txt)
