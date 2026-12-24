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
COMMIT="$(git rev-parse --short HEAD 2>/dev/null)"
if [ -z "$COMMIT" ]; then
  # A GitHub source ZIP unpacks into Aether-<full commit>; use that so results match a commit.
  COMMIT="$(basename "$PWD" | sed -nE 's/^Aether-([0-9a-f]{40})$/\1/p' | cut -c1-7)"
  COMMIT="${COMMIT:-unknown commit (no .git, not a GitHub ZIP folder)}"
fi
{
  echo "Aether preflight ${VERSION} (${BUILD}) at ${COMMIT}"
  echo "Date: $(date '+%Y-%m-%d %H:%M %Z')"
  echo "Mac: $(sysctl -n hw.model 2>/dev/null), macOS $(sw_vers -productVersion 2>/dev/null)"
  echo "Xcode: $(xcodebuild -version 2>/dev/null | head -1)"
  [ -n "$(git status --porcelain 2>/dev/null)" ] && echo "Note: the working tree has uncommitted changes"
  echo
} > "$SUMMARY"

LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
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
step "App identity (bundle ID, team, purchase)" python3 Packaging/app-identity.py --check
step "App Store compliance (guideline 5.6)" python3 Packaging/appstore-compliance-check.py
step "Security rules" python3 Packaging/security-check.py
step "Unit tests (swift test)" swift test
grep -E "Executed [0-9]+ tests" "$OUT/Unit_tests_(swift_test).log" 2>/dev/null | tail -1 | sed 's/^/      /' | tee -a "$SUMMARY"

if [ "$QUICK" = 0 ]; then
  step "App Store target compiles (Release)" xcodebuild -project AetherEngine.xcodeproj -scheme AetherEngine \
    -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build/preflight/DerivedData \
    CODE_SIGNING_ALLOWED=NO build
  # Building registers the product with Launch Services. Left registered, it becomes a stale record
  # once this folder is deleted, and the desktop can then fail to find the widget (grey placeholder).
  BUILT_APP="build/preflight/DerivedData/Build/Products/Release/Aether Engine.app"
  [ -d "$BUILT_APP" ] && "$LSREG" -u "$PWD/$BUILT_APP/Contents/PlugIns/AetherWidgets.appex" >/dev/null 2>&1
  [ -d "$BUILT_APP" ] && "$LSREG" -u "$PWD/$BUILT_APP" >/dev/null 2>&1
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
    # Launch Services can keep records of deleted copies (DerivedData, archive intermediates,
    # temporary build folders, the Trash). The desktop then fails to look up the widget
    # ("could not be looked up", bundleStubNotSupported) and shows the grey placeholder, even
    # though pluginkit lists only the right copy. So read lsregister's records, not pluginkit.
    local regs
    regs="$("$LSREG" -dump 2>/dev/null | awk '
      /^-----/ { path = "" }
      /^path:/ { sub(/^path:[ \t]+/, ""); sub(/ \(0x[0-9a-fA-F]+\)$/, ""); path = $0 }
      /^identifier:/ { id = $2; if ((id == "com.bahja90.aether" || id == "com.bahja90.aether.widgets") && path != "") print path }
    ' | sort -u)"
    echo; echo "Launch Services records for Aether (lsregister):"
    echo "$regs" | sed 's/^/  /'
    local stale=0 extra=0
    while IFS= read -r p; do
      [ -z "$p" ] && continue
      if [ ! -e "$p" ]; then echo "  stale (deleted copy): $p"; stale=$((stale + 1))
      elif [[ "$p" != "/Applications/Aether Engine.app"* ]]; then echo "  extra registered copy: $p"; extra=$((extra + 1)); fi
    done <<< "$regs"
    echo; echo "Registered widget extensions (pluginkit):"
    pluginkit -mAvvv -i com.bahja90.aether.widgets 2>/dev/null | grep -E '^\s*Path = ' | sed 's/^ *Path = /  /'
    if [ "$stale" -gt 0 ] || [ "$extra" -gt 0 ]; then
      echo
      echo "$stale stale and $extra extra registration(s): the desktop may look up the wrong copy and show"
      echo "the grey widget placeholder. Clean up (deletes no files):"
      echo "  for each path above: \"$LSREG\" -u \"<path>\""
      echo "  \"$LSREG\" -f -R \"$app\""
      echo "  killall chronod NotificationCenter"
      problems=1
    fi
    # #46: report how the widget extension is signed. A TestFlight build of 0.64.15 had only the
    # sandbox and app group entitlements on the widget (no application or team identifier, no
    # embedded profile). macOS accepts that for a team-prefixed app group, so this is reported,
    # not failed; compare it with the app's own entry on every release candidate.
    local appex="$app/Contents/PlugIns/AetherWidgets.appex"
    if [ -d "$appex" ]; then
      echo; echo "Signing (application identifier, team identifier, app group, embedded profile):"
      for bundle in "$app" "$appex"; do
        local ents; ents="$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null)"
        local line="  $(basename "$bundle"):"
        for key in com.apple.application-identifier com.apple.developer.team-identifier com.apple.security.application-groups; do
          if echo "$ents" | grep -q "$key"; then line="$line yes"; else line="$line NO"; fi
        done
        [ -f "$bundle/Contents/embedded.provisionprofile" ] && line="$line, profile yes" || line="$line, profile NO"
        echo "$line"
      done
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
