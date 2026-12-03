#!/usr/bin/env python3
"""Keep the product version and Xcode archive settings in sync.

Usage: python3 Packaging/release-version.py --next
       python3 Packaging/release-version.py --check
"""
import argparse
from pathlib import Path
import plistlib
import re

ROOT = Path(__file__).resolve().parents[1]

def main():
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument('--next', action='store_true', help='Advance the product version and archive build together')
    group.add_argument('--check', action='store_true', help='Reject inconsistent release metadata')
    parser.add_argument("--previous", help="For release commits, require a newer marketing version than this previous version")
    args = parser.parse_args()
    version = (ROOT / 'VERSION').read_text().strip()
    if not re.fullmatch(r'\d+\.\d+(?:\.\d+)?', version):
        parser.error('VERSION must have two or three integer components')
    project_path = ROOT / 'AetherEngine.xcodeproj/project.pbxproj'
    project = project_path.read_text()
    versions = re.findall(r'MARKETING_VERSION = ([^;]+);', project)
    builds = re.findall(r'CURRENT_PROJECT_VERSION = (\d+);', project)
    info_path = ROOT / 'Packaging/Info.plist'
    info = plistlib.loads(info_path.read_bytes())
    # Two configurations for the app and two for the widget extension; App Store Connect requires
    # every bundle in the app to carry the same version and build.
    if (len(versions) not in (2, 4) or set(versions) != {version} or len(builds) != len(versions)
            or len(set(builds)) != 1 or info['CFBundleShortVersionString'] != version):
        parser.error('VERSION, every Xcode configuration and packaged Info.plist must agree before releasing')
    if args.previous:
        if not re.fullmatch(r'\d+\.\d+(?:\.\d+)?', args.previous):
            parser.error('Previous version must have two or three integer components')
        current_parts = tuple(map(int, (version + '.0.0').split('.')[:3]))
        previous_parts = tuple(map(int, (args.previous + '.0.0').split('.')[:3]))
        if current_parts <= previous_parts:
            parser.error('A new app update must increase the marketing version, not only the build number')
    if args.check:
        # The README and changelog must describe the version being built, so GitHub never shows an old release.
        label = f'{version} ({builds[0]})'
        readme = (ROOT / 'README.md').read_text()
        current = re.search(r'## Current version\s+\*\*([^*]+)\*\*', readme)
        if not current or current.group(1).strip() != label:
            parser.error(f'README.md "Current version" must say **{label}**')
        changelog = (ROOT / 'CHANGELOG.md').read_text().lstrip()
        if not changelog.startswith(f'# {label}'):
            parser.error(f'CHANGELOG.md must start with a "# {label}" entry')
        print(f'Release metadata consistent: {label}; README and changelog match')
        return
    parts = version.split('.')
    parts[-1] = str(int(parts[-1]) + 1)
    next_version = '.'.join(parts)
    next_build = str(int(builds[0]) + 1)
    project = re.sub(r'MARKETING_VERSION = [^;]+;', f'MARKETING_VERSION = {next_version};', project)
    project = re.sub(r'CURRENT_PROJECT_VERSION = \d+;', f'CURRENT_PROJECT_VERSION = {next_build};', project)
    info_text = info_path.read_text()
    for key, value in [('CFBundleShortVersionString', next_version), ('CFBundleVersion', next_build)]:
        info_text, count = re.subn(r'(<key>' + key + r'</key>\s*<string>)[^<]*(</string>)', lambda m: m[1] + value + m[2], info_text)
        if count != 1:
            parser.error(f'Expected exactly one {key} in packaged Info.plist')
    (ROOT / 'VERSION').write_text(next_version + '\n')
    project_path.write_text(project)
    info_path.write_text(info_text)
    print(f'Advanced {version} ({builds[0]}) to {next_version} ({next_build})')

if __name__ == '__main__':
    main()
