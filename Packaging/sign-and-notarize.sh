#!/bin/bash
set -euo pipefail
if [ "$#" -ne 3 ]; then
  echo 'Usage: bash Packaging/sign-and-notarize.sh /path/Aether.app /path/new-output keychain-notary-profile'
  exit 2
fi
: "${AETHER_SIGN_IDENTITY:?Set your Developer ID Application signing identity}"
AETHER_INPUT="$1"
AETHER_OUTPUT="$2"
AETHER_PROFILE="$3"
AETHER_SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
test "$(uname -s)" = Darwin
test -f "$AETHER_INPUT/Contents/Info.plist"
test -f "$AETHER_INPUT/Contents/MacOS/Aether"
test ! -e "$AETHER_OUTPUT"
mkdir -p "$AETHER_OUTPUT"
ditto "$AETHER_INPUT" "$AETHER_OUTPUT/Aether.app"
codesign --force --deep --options runtime --timestamp --entitlements "$AETHER_SCRIPT_DIR/Aether.entitlements" --sign "$AETHER_SIGN_IDENTITY" "$AETHER_OUTPUT/Aether.app"
codesign --verify --deep --strict "$AETHER_OUTPUT/Aether.app"
ditto -c -k --sequesterRsrc --keepParent "$AETHER_OUTPUT/Aether.app" "$AETHER_OUTPUT/Aether-notarization.zip"
xcrun notarytool submit "$AETHER_OUTPUT/Aether-notarization.zip" --keychain-profile "$AETHER_PROFILE" --wait
xcrun stapler staple "$AETHER_OUTPUT/Aether.app"
xcrun stapler validate "$AETHER_OUTPUT/Aether.app"
spctl --assess --type execute --verbose "$AETHER_OUTPUT/Aether.app"
ditto -c -k --sequesterRsrc --keepParent "$AETHER_OUTPUT/Aether.app" "$AETHER_OUTPUT/Aether-distribution.zip"
shasum -a 256 "$AETHER_OUTPUT/Aether-distribution.zip"
