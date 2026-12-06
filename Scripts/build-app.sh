#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

swift build -c release --product GlowInk -j 4
binary_dir="$(swift build -c release --show-bin-path)"
bundle="$PWD/GlowInk.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
Scripts/build-icon.sh "$bundle/Contents/Resources/GlowInk.icns"
install -m 755 "$binary_dir/GlowInk" "$bundle/Contents/MacOS/GlowInk"
install -m 644 Scripts/Info.plist "$bundle/Contents/Info.plist"
if source_commit=$(git rev-parse --verify HEAD 2>/dev/null) &&
   git diff --quiet HEAD -- Package.swift Sources Scripts; then
  /usr/libexec/PlistBuddy -c "Add :GlowInkSourceCommit string $source_commit" "$bundle/Contents/Info.plist"
fi
if [ -n "${GLOWINK_SIGNING_IDENTITY:-}" ]; then
  codesign --force --options runtime --timestamp --sign "$GLOWINK_SIGNING_IDENTITY" "$bundle"
else
  codesign --force --sign - "$bundle"
fi
codesign --verify --strict "$bundle"
printf '%s\n' "$bundle"
