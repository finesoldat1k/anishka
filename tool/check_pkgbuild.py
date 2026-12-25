#!/usr/bin/env python3
"""Exercise PKGBUILD cache and packaging contracts without network or a real SDK."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from urllib.parse import urljoin


ROOT = Path(__file__).resolve().parent.parent
FLUTTER = r'''#!/usr/bin/python3
import json
import os
from pathlib import Path
import sys

args = sys.argv[1:]
with open(os.environ['ANISHKA_TEST_LOG'], 'a') as log:
    log.write(json.dumps({'args': args, 'exe': sys.argv[0],
                          'pub_cache': os.environ.get('PUB_CACHE')}) + '\n')
if '--version' in args:
    if '--machine' in args:
        print(json.dumps({'frameworkVersion': '@VERSION@', 'dartSdkVersion': '@DART@'}))
    else:
        print('Flutter @VERSION@ • channel stable')
        print('Tools • Dart @DART@ • DevTools 1.0.0')
elif 'pub' in args:
    ready = Path(os.environ['ANISHKA_TEST_PUB_READY'])
    if '--offline' in args and not ready.exists():
        sys.exit(1)
    ready.touch()
elif 'build' in args:
    bundle = Path('build/linux/x64/release/bundle')
    for name in ['lib/libapp.so', 'lib/libflutter_linux_gtk.so', 'data/icudtl.dat',
                 'lib/anishka_source_worker', 'lib/libquickjs_c_bridge_plugin.so',
                 'data/flutter_assets/manifest.json', 'anishka']:
        file = bundle / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text('fixture')
    (bundle / 'anishka').chmod(0o755)
    (bundle / 'lib/anishka_source_worker').chmod(0o755)
'''

GIT = r'''#!/usr/bin/python3
import json
import os
from pathlib import Path
import shutil
import sys
import time

with open(os.environ['ANISHKA_TEST_LOG'], 'a') as log:
    log.write(json.dumps({'git': sys.argv[1:]}) + '\n')
if os.environ.get('ANISHKA_TEST_CLONE_FAIL') == '1':
    sys.exit(1)
assert sys.argv[1] == 'clone', sys.argv
time.sleep(0.15)  # Make concurrent first-use bootstraps overlap.
target = Path(sys.argv[-1]) / 'bin/flutter'
target.parent.mkdir(parents=True)
shutil.copy2(os.environ['ANISHKA_TEST_SDK_TEMPLATE'], target)
'''


def executable(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content)
    path.chmod(0o755)
    return path


class RecipeTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='anishka-pkgbuild-')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.bin = self.root / 'bin'
        self.log = self.root / 'calls.jsonl'
        self.ready = self.root / 'pub-ready'
        self.ready.touch()
        self.env = os.environ | {
            'PATH': f'{self.bin}:/usr/bin:/bin',
            'ANISHKA_BUILD_CACHE': str(self.root / 'shared sdk cache'),
            'PUB_CACHE': str(self.root / 'shared pub cache'),
            'ANISHKA_TEST_LOG': str(self.log),
            'ANISHKA_TEST_PUB_READY': str(self.ready),
            'ANISHKA_TEST_SDK_TEMPLATE': str(self.root / 'sdk-template'),
        }
        self.env.pop('ANISHKA_FLUTTER', None)
        self.env.pop('ANISHKA_TEST_CLONE_FAIL', None)
        self.flutter(self.root / 'sdk-template', version='3.50.3')
        executable(self.bin / 'git', GIT)
        self.source = self.fixture('source')

    def flutter(self, path, version='3.50.3', dart='3.14.2'):
        return executable(path, FLUTTER.replace('@VERSION@', version).replace('@DART@', dart))

    def fixture(self, name):
        source = self.root / name
        for name in ['pubspec.yaml', 'LICENSE', 'linux/com.finesoldatik.anishka.desktop',
                     'linux/runner/resources/app_icon.png']:
            file = source / 'anishka' / name
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text('fixture')
        config = source / 'anishka/.dart_tool/package_config.json'
        config.parent.mkdir(parents=True)
        config.write_text(json.dumps({
            'configVersion': 2,
            'packages': [
                {'name': 'anishka', 'rootUri': '../', 'packageUri': 'lib/',
                 'languageVersion': '3.14'},
                {'name': 'dependency', 'rootUri': '/cached/dependency',
                 'packageUri': 'lib/', 'languageVersion': '3.3'},
            ],
            'generator': 'pub',
        }))
        return source

    def command(self, body, source=None):
        return ['bash', '-ec', '''
source "$1"
srcdir=$2
pkgdir=$3
msg2() { :; }
error() { printf '%s\n' "$*" >&2; }
''' + body, 'pkgbuild-check', str(ROOT / 'PKGBUILD'),
                str(source or self.source), str(self.root / 'package')]

    def run_recipe(self, body='prepare', source=None, ok=True):
        result = subprocess.run(self.command(body, source), env=self.env, cwd=self.root,
                                capture_output=True, text=True, timeout=20)
        if ok:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        else:
            self.assertNotEqual(result.returncode, 0)
        return result

    def calls(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()] if self.log.exists() else []

    def clones(self):
        return [call for call in self.calls() if 'git' in call]

    def test_path_sdk_is_reused_and_bundle_is_packaged(self):
        sdk = self.flutter(self.bin / 'flutter')
        self.run_recipe('prepare; build; package')
        self.assertEqual(self.clones(), [])
        self.assertTrue(all(call['exe'] == str(sdk) for call in self.calls()))
        self.assertTrue(all(call['pub_cache'] == self.env['PUB_CACHE'] for call in self.calls()))
        package = self.root / 'package'
        launcher = package / 'usr/bin/anishka'
        self.assertEqual(os.readlink(launcher), '../lib/anishka/anishka')
        self.assertTrue(os.access(launcher, os.X_OK))
        self.assertTrue((package / 'usr/lib/anishka/lib/libapp.so').is_file())
        self.assertTrue(os.access(package / 'usr/lib/anishka/lib/anishka_source_worker', os.X_OK))
        self.assertTrue((package / 'usr/lib/anishka/lib/libquickjs_c_bridge_plugin.so').is_file())
        self.assertTrue((package / 'usr/lib/anishka/data/flutter_assets/manifest.json').is_file())
        self.assertTrue((package / 'usr/share/licenses/anishka-git/LICENSE').is_file())

    def test_explicit_sdk_with_spaces_takes_precedence(self):
        self.flutter(self.bin / 'flutter')
        sdk = self.flutter(self.root / 'my flutter sdk/bin/flutter')
        self.env['ANISHKA_FLUTTER'] = str(sdk)
        self.run_recipe('prepare; build')
        self.assertTrue(all(call.get('exe') == str(sdk) for call in self.calls()))
        self.assertEqual(self.clones(), [])

    def test_invalid_explicit_sdk_does_not_silently_download_another(self):
        self.flutter(self.bin / 'flutter')
        self.env['ANISHKA_FLUTTER'] = str(self.root / 'missing/flutter')
        self.assertIn('not found', self.run_recipe(ok=False).stderr)
        self.assertEqual(self.clones(), [])

    def test_explicit_sdk_versions_respect_minimum(self):
        cases = [
            ('3.50.2', '3.14.2', False),
            ('3.50.3', '3.14.2', True),
            ('3.51.0', '3.14.2', True),
            ('3.50.3', '3.14.1', False),
            ('3.50.3', '4.0.0', False),
        ]
        for version, dart, supported in cases:
            with self.subTest(version=version, dart=dart):
                sdk = self.flutter(self.root / 'unsupported/flutter', version, dart)
                self.env['ANISHKA_FLUTTER'] = str(sdk)
                result = self.run_recipe(ok=supported)
                if not supported:
                    self.assertIn('requires Flutter >=', result.stderr)
        self.assertEqual(self.clones(), [])

    def test_cached_sdk_survives_a_new_source_directory(self):
        self.flutter(self.bin / 'flutter', '3.49.0')
        self.run_recipe()
        self.run_recipe(source=self.fixture('clean source'))
        self.assertEqual(len(self.clones()), 1)
        self.assertIn('--depth=1', self.clones()[0]['git'])
        self.assertTrue((Path(self.env['ANISHKA_BUILD_CACHE']) / 'flutter-3.50.3/bin/flutter').is_file())
        self.assertFalse((self.source / 'pub-cache').exists())

    def test_offline_cache_miss_downloads_dependencies_only_once(self):
        self.flutter(self.bin / 'flutter')
        self.ready.unlink()
        self.run_recipe()
        self.run_recipe(source=self.fixture('another source'))
        pub = [call['args'] for call in self.calls() if 'pub' in call.get('args', [])]
        self.assertEqual(sum('--offline' in args for args in pub), 2)
        self.assertEqual(sum('--offline' not in args for args in pub), 1)
        self.assertTrue(all('--enforce-lockfile' in args for args in pub))

    def test_failed_bootstrap_is_retryable(self):
        self.flutter(self.bin / 'flutter', '3.49.0')
        self.env['ANISHKA_TEST_CLONE_FAIL'] = '1'
        self.run_recipe(ok=False)
        cached = Path(self.env['ANISHKA_BUILD_CACHE']) / 'flutter-3.50.3'
        self.assertFalse(cached.exists())
        self.env.pop('ANISHKA_TEST_CLONE_FAIL')
        self.run_recipe()
        self.assertTrue((cached / 'bin/flutter').is_file())

    def test_concurrent_bootstrap_publishes_only_one_sdk(self):
        self.flutter(self.bin / 'flutter', '3.49.0')
        processes = [subprocess.Popen(self.command('_setup_flutter'), env=self.env,
                                      cwd=self.root, stdout=subprocess.PIPE,
                                      stderr=subprocess.PIPE, text=True) for _ in range(2)]
        try:
            for process in processes:
                out, err = process.communicate(timeout=20)
                self.assertEqual(process.returncode, 0, out + err)
        finally:
            for process in processes:
                if process.poll() is None:
                    process.kill()
                    process.wait()
        self.assertEqual(len(self.clones()), 1)

    def test_build_can_select_sdk_without_prepare(self):
        self.flutter(self.bin / 'flutter')
        self.run_recipe('build')
        args = [call['args'] for call in self.calls()]
        self.assertTrue(any('build' in call and '--no-pub' in call for call in args))
        self.assertFalse(any('pub' in call or 'precache' in call for call in args))

    def test_registrant_uri_preserves_dependency_resolution(self):
        config = self.source / 'anishka/.dart_tool/package_config.json'
        original = json.loads(config.read_text())
        self.run_recipe('cd "$srcdir/anishka"; _prepare_dart_registrant')
        updated = json.loads(config.read_text())
        self.assertEqual(updated['generator'], original['generator'])
        self.assertEqual(updated['packages'][:-1], original['packages'])
        registrant = updated['packages'][-1]
        self.assertEqual(registrant['languageVersion'], original['packages'][0]['languageVersion'])
        root = urljoin(config.as_uri(), registrant['rootUri'])
        source = urljoin(root, registrant['packageUri'] + 'dart_plugin_registrant.dart')
        self.assertEqual(source, (config.parent / 'flutter_build/dart_plugin_registrant.dart').as_uri())

    def test_registrant_setup_is_idempotent_after_pub_get(self):
        source = self.fixture('source with spaces')
        config = source / 'anishka/.dart_tool/package_config.json'
        body = 'cd "$srcdir/anishka"; _prepare_dart_registrant'
        self.run_recipe(body, source=source)
        first = config.read_bytes()
        modified = config.stat().st_mtime_ns
        self.run_recipe(body, source=source)
        self.assertEqual(config.read_bytes(), first)
        self.assertEqual(config.stat().st_mtime_ns, modified)
        config.write_text(json.dumps({'configVersion': 2, 'packages': [
            {'name': 'anishka', 'rootUri': '../', 'packageUri': 'lib/',
             'languageVersion': '3.14'},
        ]}))
        self.run_recipe(body, source=source)
        self.assertEqual(len(json.loads(config.read_text())['packages']), 2)

    def test_srcinfo_matches_makepkg(self):
        generated = subprocess.check_output(['makepkg', '--printsrcinfo'], cwd=ROOT, text=True)
        self.assertEqual(generated, (ROOT / '.SRCINFO').read_text())

    def test_sdk_minimum_agrees_across_build_entry_points(self):
        expected = json.loads((ROOT / '.fvmrc').read_text())['flutter']
        selected = self.run_recipe('printf "%s" "$_flutter_version"').stdout
        self.assertEqual(selected, expected)
        self.assertIn(f"flutter: '>={expected}'", (ROOT / 'pubspec.yaml').read_text())
        self.assertIn(f'FLUTTER_VERSION: {expected}', (ROOT / '.github/workflows/build.yml').read_text())

    def test_sdk_guard_accepts_the_minimum_and_newer_versions(self):
        for version in ['3.50.1', '3.50.2', '3.50.3', '3.51.0']:
            with self.subTest(version=version):
                sdk = self.flutter(self.bin / 'flutter', version)
                result = subprocess.run(
                    [sys.executable, ROOT / 'tool/check_flutter_version.py', '--flutter', sdk],
                    env=self.env, capture_output=True, text=True, timeout=20,
                )
                if version in ['3.50.3', '3.51.0']:
                    self.assertEqual(result.returncode, 0, result.stderr)
                else:
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn('Flutter >= 3.50.3 is required', result.stderr)


if __name__ == '__main__':
    missing = [tool for tool in ['bash', 'makepkg', 'vercmp', 'flock'] if not shutil.which(tool)]
    if missing:
        raise SystemExit('Run on Arch Linux; missing tools: ' + ', '.join(missing))
    unittest.main(verbosity=2)
