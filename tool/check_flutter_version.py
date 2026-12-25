#!/usr/bin/env python3
"""Require the Flutter release from .fvmrc or any newer compatible release."""

import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--flutter', default='flutter', help='Flutter executable to check')
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    minimum = json.loads((root / '.fvmrc').read_text())['flutter']
    executable = shutil.which(args.flutter)
    if executable is None:
        raise SystemExit(
            f'Flutter >= {minimum} is required; executable not found: {args.flutter}'
        )
    result = subprocess.run(
        [executable, '--suppress-analytics', '--no-version-check', '--version', '--machine'],
        capture_output=True, text=True, encoding='utf-8',
    )
    if result.returncode:
        raise SystemExit(result.stderr.strip() or f'Cannot check Flutter: {executable}')
    try:
        version = json.loads(result.stdout)['frameworkVersion']
    except (ValueError, KeyError):
        raise SystemExit(f'Cannot read Flutter version from: {executable}') from None
    minimum_key = _version_key(minimum)
    version_key = _version_key(version)
    if minimum_key is None or version_key is None or version_key < minimum_key:
        raise SystemExit(
            f'Flutter >= {minimum} is required; found {version}: {executable}'
        )
    print(f'Flutter {version} verified (minimum {minimum}).')


def _version_key(value):
    match = re.match(r'^(\d+)\.(\d+)\.(\d+)', value)
    return tuple(int(part) for part in match.groups()) if match else None


if __name__ == '__main__':
    main()
