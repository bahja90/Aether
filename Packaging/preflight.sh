#!/bin/bash
# Aether preflight: every automated check, run on the owner's Mac before a release candidate is
# handed over. It replaces paid GitHub macOS runs: the Mac is free and is the real target.
#
#   bash Packaging/preflight.sh                 # all checks
#   bash Packaging/preflight.sh --quick         # metadata + compliance + unit tests only
#   bash Packaging/preflight.sh --install-check # also inspect the installed copy and widget registrations
#
# Nothing here signs, uploads, deletes or changes system settings. Results go to
# build/preflight/<version>-<build>/ (summary.txt plus one log per step).
set -u
cd "$(dirname "$0")/.."

QUICK=0; INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --quick) QUICK=1 ;;
    --install-check) INSTALL=1 ;;
    *) echo "unknown option: $arg"; exit 2 ;;
  esac
done

VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Packaging/Info.plist 2>/dev/null || echo '?')"
OUT="build/preflight/${VERSION}-${BUILD}"
mkdir -p "$OUT"
SUMMARY="$OUT/summary.txt"
COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo 'no git')"
{
  echo "Aether preflight ${VERSION} (${BUILD}) at ${COMMIT}"
  echo "Date: $(date '+%Y-%m-%d %H:%M %Z')"
  echo "Mac: $(sysctl -n hw.model 2>/dev/null), macOS $(sw_vers -productVersion 2>/dev/null)"
  echo "Xcode: $(xcodebuild -version 2>/dev/null | head -1)"
  [ -n "$(git status --porcelain 2>/dev/null)" ] && echo "Note: the working tree has uncommitted changes"
  echo
} > "$SUMMARY"

FAILED=0
step() { # step <name> <command...>
  local name="$1"; shift
  local log="$OUT/$(echo "$name" | tr ' /' '__').log"
  printf '%-44s' "$name"
  local start=$SECONDS
  if "$@" > "$log" 2>&1; then
    echo "PASS ($((SECONDS - start)) s)"; echo "PASS  $name ($((SECONDS - start)) s)" >> "$SUMMARY"
  else
    echo "FAIL ($((SECONDS - start)) s), see $log"; echo "FAIL  $name, see $log" >> "$SUMMARY"
    tail -25 "$log" | sed 's/^/      /'
    FAILED=$((FAILED + 1))
  fi
}

step "Version, README and changelog agree" python3 Packaging/release-version.py --check
step "App Store compliance (guideline 5.6)" python3 Packaging/appstore-compliance-check.py
step "Unit tests (swift test)" swift test
grep -E "Executed [0-9]+ tests" "$OUT/Unit_tests_(swift_test).log" 2>/dev/null | tail -1 | sed 's/^/      /' | tee -a "$SUMMARY"

if [ "$QUICK" = 0 ]; then
  step "App Store target compiles (Release)" xcodebuild -project AetherEngine.xcodeproj -scheme AetherEngine \
    -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build/preflight/DerivedData \
    CODE_SIGNING_ALLOWED=NO build
  step "Preview build (swift build)" swift build
  step "Launch, responsiveness and memory smoke" python3 Packaging/launch-smoke-test.py "$(swift build --show-bin-path)/Aether"
fi

if [ "$INSTALL" = 1 ]; then
  install_check() {
    local app="/Applications/Aether Engine.app" problems=0
    if [ -d "$app" ]; then
      local v b
      v="$(defaults read "$app/Contents/Info" CFBundleShortVersionString 2>/dev/null)"
      b="$(defaults read "$app/Contents/Info" CFBundleVersion 2>/dev/null)"
      echo "Installed: $v ($b)"
      [ "$v" = "$VERSION" ] || { echo "Installed version $v is not this candidate $VERSION"; problems=1; }
    else
      echo "Not installed in /Applications"; problems=1
    fi
    echo; echo "Copies of the app on disk (Spotlight):"
    mdfind "kMDItemCFBundleIdentifier == 'com.bahja90.aether'" | sed 's/^/  /'
    echo; echo "Registered widget extensions (pluginkit):"
    local regs
    regs="$(pluginkit -mAvvv -i com.bahja90.aether.widgets 2>/dev/null | grep -E '^\s*Path = ' | sed 's/^ *Path = //')"
    echo "$regs" | sed 's/^/  /'
    local count missing=0
    count="$(echo "$regs" | grep -c . || true)"
    while IFS= read -r p; do [ -n "$p" ] && [ ! -e "$p" ] && { echo "  missing on disk: $p"; missing=1; }; done <<< "$regs"
    if [ "$count" -gt 1 ] || [ "$missing" = 1 ]; then
      echo "More than one widget registration, or one pointing at a deleted copy: widgets may show the grey placeholder."
      echo "Clean up (no files deleted): remove old copies from DerivedData/Archives you no longer need, then"
      echo "  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f -R \"$app\""
      echo "  killall chronod NotificationCenter"
      problems=1
    fi
    return $problems
  }
  step "Installed copy and widget registrations" install_check
fi

echo >> "$SUMMARY"
if [ "$FAILED" = 0 ]; then
  echo "RESULT: all automated checks passed" | tee -a "$SUMMARY"
else
  echo "RESULT: $FAILED check(s) failed; this build is not a release candidate" | tee -a "$SUMMARY"
fi
echo "Summary: $SUMMARY"
exit "$FAILED"
