#!/bin/bash
set -euo pipefail
if [ "$#" -ne 2 ]; then
  echo 'Usage: bash Packaging/build-icon.sh source.png output.icns'
  exit 2
fi
AETHER_ICON_SOURCE="$1"
AETHER_ICON_OUTPUT="$2"
test "$(uname -s)" = Darwin
test -f "$AETHER_ICON_SOURCE"
AETHER_ICON_WORK="$(mktemp -d -t aether-icon)"
mkdir "$AETHER_ICON_WORK/Aether.iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$AETHER_ICON_SOURCE" --out "$AETHER_ICON_WORK/Aether.iconset/icon_${size}x${size}.png" >/dev/null
  doubled=$((size * 2))
  sips -z "$doubled" "$doubled" "$AETHER_ICON_SOURCE" --out "$AETHER_ICON_WORK/Aether.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil --convert icns "$AETHER_ICON_WORK/Aether.iconset" --output "$AETHER_ICON_OUTPUT"
test -s "$AETHER_ICON_OUTPUT"
