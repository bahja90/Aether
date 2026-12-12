#!/usr/bin/env python3
"""App Store compliance check for Aether (runs on Linux or macOS, no Xcode needed).

Apple rejected Aether under Guideline 5.6 in December 2026 for "features that appear to have
been intentionally hidden during the review process". The App Store build must contain no
hidden, environment-switched or remote-switched behaviour. This script reads the source the
App Store target compiles and fails when it finds a pattern that could read as hidden code.

Errors (exit 1):
  * an environment-variable read (ProcessInfo...environment / getenv) that the App Store build
    compiles, i.e. not inside `#if !APPSTORE`, the `#else` of `#if APPSTORE`, or `#if DEBUG`
  * a self-update mechanism (UpdateService, update feed keys, Sparkle) in App Store sources
  * runtime code loading or method swizzling (dlopen, dlsym, method_exchangeImplementations)
  * an update-feed key in the App Store Info.plist
  * the AetherEngine target's configurations not compiling with the APPSTORE condition

Warnings (printed, exit 0) need a human look before submission:
  * names that suggest hidden or remotely switched features (featureFlag, killSwitch, ...)
  * modifier-key checks that could reveal a hidden menu (Option-click)
  * temporary-exception or library-validation entitlements

Run:  python3 Packaging/appstore-compliance-check.py [repo-root]
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
APP_SOURCES = [ROOT / "Sources" / "Aether", ROOT / "Extensions" / "AetherWidgets"]
APPSTORE_PLIST = ROOT / "Packaging" / "AppStore-Info.plist"
APPSTORE_ENTITLEMENTS = ROOT / "Packaging" / "AppStore.entitlements"
PBXPROJ = ROOT / "AetherEngine.xcodeproj" / "project.pbxproj"

ENV_READ = re.compile(r"ProcessInfo\s*\.\s*processInfo\s*\.\s*environment|\bgetenv\s*\(|\bsetenv\s*\(")
FORBIDDEN = [
    (re.compile(r"\bUpdateService\b"), "self-update service (Apple delivers updates)"),
    (re.compile(r"AetherUpdateFeedURL|SUFeedURL|\bSparkle\b|\bSUUpdater\b"), "update feed / Sparkle"),
    (re.compile(r"\bdlopen\s*\(|\bdlsym\s*\("), "runtime code loading"),
    (re.compile(r"method_exchangeImplementations|method_setImplementation"), "method swizzling"),
    (re.compile(r"PrivateFrameworks"), "private framework"),
]
SUSPICIOUS = [
    (re.compile(r"featureFlag|FeatureFlag|killSwitch|KillSwitch|remoteConfig|RemoteConfig|easterEgg|EasterEgg|"
                r"debugMenu|DebugMenu|secretMenu|hiddenFeature|isInternalBuild|unlockAll", re.I),
     "name suggests a hidden or remotely switched feature"),
    (re.compile(r"modifierFlags\s*\.\s*contains\s*\(\s*\.option\s*\)"), "Option-key check: make sure it reveals nothing hidden"),
]

# Directive handling. Each frame: (branch_excluded_from_appstore, kind) where kind tells how #else flips.
IF_RE = re.compile(r"^\s*#if\s+(.*)$")
ELSEIF_RE = re.compile(r"^\s*#elseif\b")
ELSE_RE = re.compile(r"^\s*#else\b")
ENDIF_RE = re.compile(r"^\s*#endif\b")


def classify(condition: str) -> str:
    c = condition.split("//")[0].strip()
    if c in ("APPSTORE", "(APPSTORE)"):
        return "appstore"          # true branch is App Store code; #else is not
    if c in ("!APPSTORE", "!(APPSTORE)"):
        return "not-appstore"      # true branch is excluded; #else is App Store code
    if c in ("DEBUG", "(DEBUG)"):
        return "debug"             # Release archives exclude it
    return "other"                 # unknown: assume compiled (conservative)


def strip_comments(line: str, in_block: bool) -> tuple[str, bool]:
    out, i = [], 0
    while i < len(line):
        if in_block:
            end = line.find("*/", i)
            if end < 0:
                return "".join(out), True
            i, in_block = end + 2, False
        elif line.startswith("//", i):
            break
        elif line.startswith("/*", i):
            in_block, i = True, i + 2
        else:
            out.append(line[i]); i += 1
    return "".join(out), in_block


def scan_swift(path: Path, errors: list[str], warnings: list[str]) -> None:
    stack: list[list] = []  # [kind, excluded]
    in_block = False
    for number, raw in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
        where = f"{path.relative_to(ROOT)}:{number}"
        if m := IF_RE.match(raw):
            kind = classify(m.group(1))
            stack.append([kind, kind in ("not-appstore", "debug")])
            continue
        if ELSEIF_RE.match(raw):
            if stack:
                stack[-1] = ["other", False]
            continue
        if ELSE_RE.match(raw):
            if stack:
                kind = stack[-1][0]
                stack[-1][1] = kind == "appstore"  # #else of `#if APPSTORE` is excluded
            continue
        if ENDIF_RE.match(raw):
            if stack:
                stack.pop()
            continue
        code, in_block = strip_comments(raw, in_block)
        if not code.strip() or any(frame[1] for frame in stack):
            continue
        if ENV_READ.search(code):
            errors.append(f"{where}: environment variable read in App Store code; wrap it in `#if !APPSTORE`")
        for pattern, why in FORBIDDEN:
            if pattern.search(code):
                errors.append(f"{where}: {why}")
        for pattern, why in SUSPICIOUS:
            if pattern.search(code):
                warnings.append(f"{where}: {why}")


def check_project(errors: list[str]) -> None:
    if not PBXPROJ.exists():
        errors.append("AetherEngine.xcodeproj/project.pbxproj not found")
        return
    configs = [line for line in PBXPROJ.read_text(encoding="utf-8").splitlines()
               if "isa = XCBuildConfiguration" in line and "PRODUCT_BUNDLE_IDENTIFIER = com.bahja90.aether;" in line]
    if not configs:
        errors.append("project.pbxproj: no AetherEngine (com.bahja90.aether) build configurations found")
    for line in configs:
        name = re.search(r"name = (\w+);", line)
        if not re.search(r"SWIFT_ACTIVE_COMPILATION_CONDITIONS = \"[^\"]*\bAPPSTORE\b", line):
            errors.append(f"project.pbxproj: AetherEngine {name.group(1) if name else '?'} configuration "
                          "does not compile with APPSTORE, so test hooks would ship")


def check_plists(errors: list[str], warnings: list[str]) -> None:
    if APPSTORE_PLIST.exists():
        text = APPSTORE_PLIST.read_text(encoding="utf-8")
        for key in ("AetherUpdateFeedURL", "SUFeedURL", "SUPublicEDKey"):
            if key in text:
                errors.append(f"{APPSTORE_PLIST.relative_to(ROOT)}: contains {key} (update feed)")
    if APPSTORE_ENTITLEMENTS.exists():
        text = APPSTORE_ENTITLEMENTS.read_text(encoding="utf-8")
        for key in ("temporary-exception", "disable-library-validation", "allow-dyld-environment-variables",
                    "get-task-allow"):
            if key in text:
                warnings.append(f"{APPSTORE_ENTITLEMENTS.relative_to(ROOT)}: {key} entitlement needs a review note")


# Third-party games, films and shows that catalog art may depict. Such art must say so openly
# (catalog key `fanArt`), never be disguised by a neutral title (App Review 5.2.1 / 5.6, Dec 2026).
FRANCHISE_TERMS = ("gta", "grand theft auto", "vice city", "leonida", "elden ring", "phantom blade")
CATALOGS = (ROOT / "Sources/Aether/Resources/catalog.json", ROOT / "Content/catalog.json")


def check_catalogs(errors: list[str]) -> None:
    import json
    texts = []
    for path in CATALOGS:
        if not path.exists():
            continue
        text = path.read_text(encoding="utf-8")
        texts.append(text)
        try:
            items = json.loads(text).get("wallpapers", [])
        except ValueError as error:
            errors.append(f"{path.relative_to(ROOT)}: not valid JSON ({error})")
            continue
        for item in items:
            words = " ".join([item.get("collection", ""), *item.get("tags", []),
                              item.get("remoteAsset", {}).get("url", "")]).lower().replace("%20", " ")
            if any(term in words for term in FRANCHISE_TERMS):
                notice = item.get("fanArt") or {}
                if not notice.get("work") or not notice.get("owner"):
                    errors.append(f"{path.relative_to(ROOT)}: \"{item.get('title')}\" depicts a third-party "
                                  "work but has no `fanArt` notice (say so openly, App Review 5.2.1/5.6)")
    if len(texts) == 2 and texts[0] != texts[1]:
        errors.append("Content/catalog.json and the bundled catalog differ; keep both copies identical")


def main() -> int:
    errors: list[str] = []
    warnings: list[str] = []
    files = sorted(p for base in APP_SOURCES if base.exists() for p in base.rglob("*.swift"))
    if not files:
        errors.append("no Swift sources found under Sources/Aether or Extensions/AetherWidgets")
    for path in files:
        scan_swift(path, errors, warnings)
    check_project(errors)
    check_plists(errors, warnings)
    check_catalogs(errors)
    for line in warnings:
        print(f"warning: {line}")
    for line in errors:
        print(f"error: {line}")
    print(f"App Store compliance: {len(files)} Swift files, {len(errors)} errors, {len(warnings)} warnings")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
