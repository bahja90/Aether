#!/usr/bin/env python3
"""Security rules every change to Aether must keep (Docs/SECURITY.md). Linux or macOS, no Xcode.

It reads the source, entitlements and workflows and fails on patterns that would bring back a
weakness that was fixed on purpose. It does not replace a review: it catches the known ones.

Run:  python3 Packaging/security-check.py [repo-root]
"""
from __future__ import annotations

import plistlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
SOURCES = [ROOT / "Sources" / "Aether", ROOT / "Extensions"]

# pattern, why, files allowed to use it
SWIFT_RULES = [
    (re.compile(r"\bAVURLAsset\s*\(\s*url\s*:|\bAVPlayerItem\s*\(\s*url\s*:|\bAVPlayer\s*\(\s*url\s*:"),
     "open videos with UntrustedMedia.video or .playerItem (a movie must not load other files or addresses)",
     {"UntrustedMedia.swift"}),
    (re.compile(r"\bURLSession\s*\.\s*shared\b"),
     "use a session without cookies that checks redirects (see CommunityStore, RemoteWallpaperCatalog)", set()),
    (re.compile(r"\"http://"), "plain http address", set()),
    (re.compile(r"\bProcess\s*\(\s*\)|\bNSTask\b|\bposix_spawn|\bNSAppleScript\b|\bpopen\s*\("),
     "Aether never starts another program or script", set()),
    (re.compile(r"\bLocalizedStringKey\s*\(\s*stringLiteral\s*:"),
     "text from people or files must not be a translation key; use Text(verbatim:)", set()),
    (re.compile(r"\bunarchiveObject\s*\(|\bunarchiveTopLevelObjectWithData\b|requiresSecureCoding\s*=\s*false"),
     "insecure unarchiving", set()),
    (re.compile(r"\bWKWebView\b|\bJSContext\b"), "wallpapers and Scenes never contain code; no web view or script engine", set()),
    (re.compile(r"\bInsecure\s*\.\s*(MD5|SHA1)\b"), "weak hash; use SHA256", set()),
]

SECRETS = [
    (re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |ENCRYPTED )?PRIVATE KEY-----"), "private key"),
    (re.compile(r"\bAKIA[0-9A-Z]{16}\b"), "AWS access key"),
    (re.compile(r"\bgh[pousr]_[A-Za-z0-9]{36,}\b|\bgithub_pat_[A-Za-z0-9_]{50,}"), "GitHub token"),
    (re.compile(r"\bre_[A-Za-z0-9]{8,}_[A-Za-z0-9]{16,}\b"), "Resend key"),
    (re.compile(r"\bsk-[A-Za-z0-9_-]{32,}"), "API key"),
]
SECRET_FILES = {".p8", ".p12", ".pem", ".key", ".mobileprovision", ".provisionprofile", ".env"}

# A new entitlement widens what a break-in could reach: add it here together with the reason in Docs/SECURITY.md.
ENTITLEMENTS = {
    "Packaging/AppStore.entitlements": {
        "com.apple.security.app-sandbox", "com.apple.security.application-groups",
        "com.apple.security.device.audio-input", "com.apple.security.files.user-selected.read-write",
        "com.apple.security.network.client", "com.apple.security.personal-information.calendars",
        "com.apple.developer.ubiquity-kvstore-identifier",
    },
    "Packaging/Widgets.entitlements": {"com.apple.security.app-sandbox", "com.apple.security.application-groups"},
}

USES = re.compile(r"^\s*(?:-\s*)?uses:\s*([^\s#]+)")


def swift(errors: list[str]) -> int:
    files = sorted(p for base in SOURCES if base.exists() for p in base.rglob("*.swift"))
    if not files:
        errors.append("no Swift sources found")
    for path in files:
        for number, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            if line.lstrip().startswith("//"):
                continue
            for pattern, why, allowed in SWIFT_RULES:
                if path.name not in allowed and pattern.search(line):
                    errors.append(f"{path.relative_to(ROOT)}:{number}: {why}")
    return len(files)


def tracked() -> list[Path]:
    try:
        listed = subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True).stdout
        files = [ROOT / name.decode() for name in listed.split(b"\0") if name]
        if files:
            return files
    except (OSError, subprocess.CalledProcessError):
        pass
    # A source ZIP has no .git.
    return [p for p in ROOT.rglob("*") if p.is_file() and not {".git", ".build", "build"} & set(p.relative_to(ROOT).parts)]


def secrets(errors: list[str]) -> None:
    for path in tracked():
        if not path.is_file():
            continue
        name = path.relative_to(ROOT)
        if path.suffix.lower() in SECRET_FILES or path.name.startswith(".env"):
            errors.append(f"{name}: keys, certificates and .env files are never committed")
        if path.stat().st_size > 2_000_000:
            continue
        text = path.read_text(encoding="utf-8", errors="ignore")
        for pattern, what in SECRETS:
            if pattern.search(text):
                errors.append(f"{name}: looks like it contains a {what}")


def entitlements(errors: list[str]) -> None:
    for name, allowed in ENTITLEMENTS.items():
        path = ROOT / name
        if not path.exists():
            errors.append(f"{name} not found")
            continue
        values = plistlib.loads(path.read_bytes())
        if values.get("com.apple.security.app-sandbox") is not True:
            errors.append(f"{name}: the App Sandbox must stay on")
        for key in sorted(set(values) - allowed):
            errors.append(f"{name}: new entitlement {key}")
    for path in (ROOT / "Packaging").glob("*Info.plist"):
        if "NSAppTransportSecurity" in plistlib.loads(path.read_bytes()):
            errors.append(f"{path.relative_to(ROOT)}: no App Transport Security exceptions")


def workflows(errors: list[str]) -> None:
    for path in sorted((ROOT / ".github" / "workflows").glob("*.y*ml")):
        name = path.relative_to(ROOT)
        text = path.read_text(encoding="utf-8")
        if "pull_request_target" in text:
            errors.append(f"{name}: pull_request_target runs strangers' code with this repository's rights")
        if not re.search(r"^permissions:\s*\n\s+contents: read\s*$", text, re.M):
            errors.append(f"{name}: top-level permissions must be contents: read")
        checkouts = 0
        for number, line in enumerate(text.splitlines(), 1):
            if not (match := USES.match(line)):
                continue
            action = match.group(1)
            checkouts += action.startswith("actions/checkout@")
            if not action.startswith("./") and not re.search(r"@[0-9a-f]{40}$", action):
                errors.append(f"{name}:{number}: pin {action} to a full commit SHA (tags can be moved)")
        if text.count("persist-credentials: false") < checkouts:
            errors.append(f"{name}: every checkout needs persist-credentials: false")


def main() -> int:
    errors: list[str] = []
    count = swift(errors)
    secrets(errors)
    entitlements(errors)
    workflows(errors)
    for line in errors:
        print(f"error: {line}")
    print(f"Security rules: {count} Swift files, {len(errors)} errors")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
