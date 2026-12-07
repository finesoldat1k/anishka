#!/usr/bin/env python3
"""Run browser HLS tests with the bundled library available to Flutter's test server."""

import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--flutter', default='flutter', help='Flutter executable to use')
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    flutter = shutil.which(args.flutter)
    if flutter is None:
        raise SystemExit(f'Flutter executable not found: {args.flutter}')

    # Flutter's browser test server serves test/, not build/unit_test_assets/.
    # Keep this copy available until the browser exits, then remove it.
    with tempfile.TemporaryDirectory(prefix='.browser-assets-', dir=root / 'test') as directory:
        assets = Path(directory)
        shutil.copytree(
            root / 'third_party/media_kit/assets/web',
            assets / 'assets/packages/media_kit/assets/web',
        )
        return subprocess.run(
            [
                flutter, 'test', '--no-pub', '--platform', 'chrome',
                f'--dart-define=ANISHKA_BROWSER_ASSETS={assets.name}/',
                '--reporter', 'expanded',
                'test/web_hls_playback_test.dart',
                'test/web_hls_bundle_test.dart',
            ],
            cwd=root,
        ).returncode


if __name__ == '__main__':
    raise SystemExit(main())
