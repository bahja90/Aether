#!/usr/bin/env python3
"""The app's identity with Apple: bundle ID, team and everything named after them.

Apple ties a bundle ID to the first account that uploads a build with it, also after the app
was removed. While no account is chosen the team is empty: everything builds unsigned, and an
archive needs a team first. A new developer account therefore needs a new bundle ID, and with it a new widget
ID, app group and in-app purchase ID. This changes all of them together.

Usage: python3 Packaging/app-identity.py --check
       python3 Packaging/app-identity.py --team ABCDE12345 --bundle-id app.example.name [--dry-run]
"""
import argparse
from pathlib import Path
import plistlib
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
PROJECT = 'AetherEngine.xcodeproj/project.pbxproj'
PURCHASES = 'Sources/Aether/Services/PurchaseStore.swift'
# Everything the build, its checks and its instructions read. The changelog, the release status and
# the decision records keep the old ID: they describe what was true then.
FILES = [
    PROJECT, PURCHASES,
    'Packaging/Info.plist', 'Packaging/AppStore-Info.plist', 'Packaging/Widgets-Info.plist',
    'Packaging/AppStore.entitlements', 'Packaging/Widgets.entitlements',
    'Packaging/appstore-compliance-check.py', 'Packaging/preflight.sh',
    'Packaging/APP_STORE_UPLOAD.md', 'Packaging/MONETIZATION_AND_TESTFLIGHT.md',
    'Sources/Aether/Services/CatalogKeyStore.swift', 'Sources/Aether/Services/WidgetBridge.swift',
    'Extensions/AetherWidgets/AetherWidgets.swift',
    'Tests/AetherTests/Release0654Tests.swift', 'Tests/AetherTests/Release0656Tests.swift',
    '.github/workflows/appstore-archive.yml',
    'Docs/ARCHITECTURE.md', 'Docs/modules/build-release.md', 'Docs/modules/purchases.md', 'Docs/modules/saved-data.md',
]
BUNDLE_ID = re.compile(r'[A-Za-z][A-Za-z0-9-]*(\.[A-Za-z0-9][A-Za-z0-9-]*){2,}')
TEAM = re.compile(r'[A-Z0-9]{10}')


def read(name):
    return (ROOT / name).read_text(encoding='utf-8')


def current():
    """(bundle ID, team) of the build, or an error when its parts disagree."""
    project = read(PROJECT)
    teams = re.findall(r'DEVELOPMENT_TEAM = "?([^";]*)"?;', project)
    ids = re.findall(r'PRODUCT_BUNDLE_IDENTIFIER = "?([^";]+)"?;', project)
    bundle = plistlib.loads((ROOT / 'Packaging/Info.plist').read_bytes())['CFBundleIdentifier']
    problems = []
    if len(teams) != 4 or len(set(teams)) != 1:
        problems.append(f'project.pbxproj: the app and the widget must name one team, or none, in all 4 configurations, found {teams}')
    if sorted(ids) != sorted([bundle, bundle, f'{bundle}.widgets', f'{bundle}.widgets']):
        problems.append(f'project.pbxproj: bundle IDs {ids} do not belong to {bundle}')
    group = f'$(TeamIdentifierPrefix){bundle}.shared'
    for name in FILES[3:7]:
        if group not in read(name):
            problems.append(f'{name}: app group is not {group}')
    if f'watermarkProductID = "{bundle}.removeWatermark"' not in read(PURCHASES):
        problems.append(f'{PURCHASES}: purchase ID is not {bundle}.removeWatermark')
    for name in ('Sources/Aether/Services/WidgetBridge.swift', 'Extensions/AetherWidgets/AetherWidgets.swift'):
        for signal in ('next', 'pause'):
            if f'"{bundle}.widget.{signal}"' not in read(name):
                problems.append(f'{name}: the {signal} signal is not {bundle}.widget.{signal}')
    return bundle, (teams or ['?'])[0] or 'none', problems


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true', help='Fail when the parts of the identity disagree')
    parser.add_argument('--team', help='Team ID of the new account (Membership details, 10 characters)')
    parser.add_argument('--bundle-id', help='New bundle ID; it can never be changed after the first upload')
    parser.add_argument('--dry-run', action='store_true', help='Only list what would change')
    args = parser.parse_args()
    bundle, team, problems = current()
    if problems:
        print('\n'.join(problems))
        sys.exit(1)
    if args.check:
        print(f'App identity consistent: {bundle}, team {team}')
        return
    if not args.team or not args.bundle_id:
        parser.error('give --check, or both --team and --bundle-id')
    if not TEAM.fullmatch(args.team):
        parser.error('a team ID has 10 capital letters and digits')
    if not BUNDLE_ID.fullmatch(args.bundle_id) or len(args.bundle_id) > 120:
        parser.error('a bundle ID has at least three parts of letters, digits and hyphens, separated by dots')
    if args.bundle_id != bundle and args.bundle_id.startswith(bundle):
        parser.error('the new bundle ID may not start with the current one')
    # Whole IDs only: com.example.app must not match inside com.example.apple.
    whole = re.compile(r'(?<![A-Za-z0-9.-])' + re.escape(bundle) + r'(?![A-Za-z0-9-])')
    for name in FILES:
        old = read(name)
        new, count = whole.subn(args.bundle_id, old)
        if name == PROJECT:
            new = re.sub(r'DEVELOPMENT_TEAM = [^;]+;', f'DEVELOPMENT_TEAM = {args.team};', new)
        if new != old:
            print(f'{name}: {count} mention(s) of the bundle ID' + (', team' if name == PROJECT else ''))
            if not args.dry_run:
                (ROOT / name).write_text(new, encoding='utf-8')
    if args.dry_run:
        return
    _, _, problems = current()
    if problems:
        print('\n'.join(problems))
        sys.exit(1)
    print(f'''
Done: {args.bundle_id}, team {args.team}. Create in App Store Connect with exactly these names:
  App bundle ID      {args.bundle_id}
  Widget bundle ID   {args.bundle_id}.widgets
  In-app purchase    {args.bundle_id}.removeWatermark
Set on the website (Cloudflare Pages variables), then deploy it again:
  APP_BUNDLE_ID      {args.bundle_id}
  APP_PRODUCT_ID     {args.bundle_id}.removeWatermark
Then run: bash Packaging/preflight.sh''')


if __name__ == '__main__':
    main()
