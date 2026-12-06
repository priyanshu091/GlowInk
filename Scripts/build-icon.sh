#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

mkdir -p .build/GlowInk.iconset
swift Scripts/DrawIcon.swift "$PWD/.build/GlowInk-icon.png"
for points in 16 32 128 256 512; do
  sips -z "$points" "$points" .build/GlowInk-icon.png \
    --out ".build/GlowInk.iconset/icon_${points}x${points}.png" >/dev/null
  pixels=$((points * 2))
  sips -z "$pixels" "$pixels" .build/GlowInk-icon.png \
    --out ".build/GlowInk.iconset/icon_${points}x${points}@2x.png" >/dev/null
done
iconutil -c icns .build/GlowInk.iconset -o "$1"
