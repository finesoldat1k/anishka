#!/usr/bin/env python3
"""Sync Arch package metadata from the app version in pubspec.yaml."""

import argparse
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parent.parent


def replace_field(text, pattern, value, path):
    updated, count = re.subn(pattern, lambda match: match[1] + value, text, flags=re.M)
    if count != 1:
        raise SystemExit(f'Expected one matching version field in {path}.')
    return updated


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='Check without modifying files')
    args = parser.parse_args()

    pubspec = (ROOT / 'pubspec.yaml').read_text(encoding='utf-8')
    versions = re.findall(r'^version:[ \t]*(\d+\.\d+\.\d+)\+([1-9]\d*)[ \t]*$', pubspec, re.M)
    if len(versions) != 1:
        raise SystemExit('Set one version: X.Y.Z+N in pubspec.yaml, with a positive build number N.')
    version, build = versions[0]

    recipe_path = ROOT / 'PKGBUILD'
    recipe = recipe_path.read_text(encoding='utf-8')
    current = re.search(r'^pkgver=(\S+)$', recipe, re.M)
    if current is None:
        raise SystemExit('Cannot read pkgver from PKGBUILD.')
    same_version = re.fullmatch(re.escape(version) + r'(?:\.r\d+\.g[0-9a-f]+)?', current[1])
    # Keep makepkg's VCS suffix and packaging revision within the same release.
    # A new release starts at pkgrel=1; pkgver() will add the current Git revision.
    if not same_version:
        recipe = replace_field(recipe, r'^(pkgver=).*$', version, recipe_path.name)
        recipe = replace_field(recipe, r'^(pkgrel=).*$', '1', recipe_path.name)

    srcinfo_path = ROOT / '.SRCINFO'
    srcinfo = srcinfo_path.read_text(encoding='utf-8')
    for field in ('pkgver', 'pkgrel'):
        match = re.search(rf'^{field}=(\S+)$', recipe, re.M)
        if match is None:
            raise SystemExit(f'Cannot read {field} from PKGBUILD.')
        srcinfo = replace_field(srcinfo, rf'^([ \t]+{field} = ).*$', match[1], srcinfo_path.name)

    changes = [
        (path, text) for path, text in [(recipe_path, recipe), (srcinfo_path, srcinfo)]
        if path.read_text(encoding='utf-8') != text
    ]
    if args.check and changes:
        print('Run python3 tool/sync_version.py to update: ' +
              ', '.join(path.name for path, _ in changes), file=sys.stderr)
        return 1
    for path, text in changes:
        path.write_text(text, encoding='utf-8', newline='\n')
        print(f'Updated {path.name}')
    print(f'App version {version}+{build}: Arch metadata is in sync.')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
