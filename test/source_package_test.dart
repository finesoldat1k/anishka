import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';
import 'package:anishka/data/services/source_modules/source_module_store.dart';
import 'package:anishka/data/storage/app_data_files_native.dart';
import 'package:anishka/data/storage/app_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late NativeAppDataFiles files;
  late SharedPreferences prefs;
  AppStorage? active;

  Future<void> close() async {
    final storage = active;
    active = null;
    await storage?.close();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    directory = await Directory.systemTemp.createTemp('anishka-packages-');
    files = NativeAppDataFiles(directory.path);
    addTearDown(() => directory.delete(recursive: true));
    addTearDown(close);
  });

  Future<SourceModuleStore> open() async {
    // A restart closes the old directory watchers before opening new ones.
    await close();
    active = await AppStorage.open(prefs, files: files);
    return active!.sourceModules;
  }

  test('closing during startup finishes seeding before a restart', () async {
    final store = SourceModuleStore(files, sourceAssets: rootBundle);
    final startup = store.initialize();
    await store.close();
    final packages = await files.listSourcePackages();
    await startup;
    expect(packages, ['anishka']);
    expect((await open()).bundledModules, hasLength(8));
  });

  test('first launch seeds a standalone package; a restart preserves edits and trust boundaries', () async {
    final first = await open();
    expect(first.warnings, isEmpty);
    expect(await files.listSourcePackages(), ['anishka']);
    final manifest =
        jsonDecode((await files.read('sources/anishka/manifest.json'))!) as Map;
    expect(manifest['format'], 'anishka.source-package');
    expect(
      first.modules.map((item) => item.id),
      (manifest['modules'] as List).map((row) => row['id']),
    );
    expect(first.bundledModules, hasLength(8));
    for (final row in manifest['modules'] as List) {
      final name = row['script'] as String;
      expect(
        await files.read('sources/anishka/$name'),
        await rootBundle.loadString('assets/source_modules/$name'),
      );
    }

    final changed = '${first.modules.first.script}\n// edited';
    await files.writeAtomic('sources/anishka/anilibria.js', changed);
    manifest['modules'][1]['hosts'].add('different.example');
    await files.writeAtomic(
      'sources/anishka/manifest.json',
      jsonEncode(manifest),
    );
    final reopened = await open();
    expect(reopened.modules.first.script, changed);
    expect(reopened.bundledModules, hasLength(6));
    expect(await reopened.trustFor(reopened.modules.first), isNull);
    expect(await reopened.trustFor(reopened.modules[1]), isNull);
    expect(await reopened.trustFor(reopened.modules[2]), isTrue);
  });

  test('a broken package, duplicate ID or linked file cannot shadow other providers', () async {
    await files.writeAtomic('sources/broken/manifest.json', '{');
    await files.writeAtomic('elsewhere.js', 'module.exports = {};');
    await files.writeAtomic(
      'sources/community/manifest.json',
      _manifest([
        _entry('kodik', 'example.js'),
        _entry('invalid', '../../elsewhere.js'),
        _entry('linked', 'linked.js'),
        _entry('missing', 'missing.js'),
        _entry('good', 'example.js'),
      ]),
    );
    await files.writeAtomic(
      'sources/community/example.js',
      'module.exports = {};',
    );
    await Link(files.pathFor('sources/community/linked.js'))
        .create(files.pathFor('elsewhere.js'));
    final store = await open();
    expect(store.warnings, hasLength(5));
    expect(store.bundledModules, hasLength(8));
    expect(store.installedModules.single.id, 'good');
    final package = store.packages.last;
    expect(package.scriptNames['good'], 'example.js');
    expect(package.warnings, hasLength(4));
    expect(
      package.warnings.every((warning) => warning.startsWith('community')),
      isTrue,
    );
    expect(await store.trustFor(store.installedModules.single), isNull);
  });

  test('a running registry picks up package creation, script and manifest replacements, and removal', () async {
    await initializeSourceModuleRuntime();
    final store = await open();
    final services = AppServices(prefs: prefs, sourceModules: store);
    addTearDown(services.dispose);
    final registry = services.registry;
    final builtIn = store.modules.first;

    Future<void> change(
      Future<void> Function() write,
      bool Function() check,
    ) async {
      final done = Completer<void>();
      void onChange() {
        if (!done.isCompleted && check()) done.complete();
      }

      services.addListener(onChange);
      try {
        await write();
        await done.future.timeout(const Duration(seconds: 5));
      } finally {
        services.removeListener(onChange);
      }
    }

    await change(() async {
      await files.writeAtomic(
        'sources/community/one.js',
        'module.exports = {};',
      );
      await files.writeAtomic(
        'sources/community/two.js',
        'module.exports = {};',
      );
      await files.writeAtomic(
        'sources/community/manifest.json',
        _manifest([_entry('second', 'two.js'), _entry('first', 'one.js')]),
      );
    }, () => registry.getSourceProvider('first') != null);
    expect(registry.allSources.skip(8).map((p) => p.id), ['second', 'first']);
    final previous = store.modules.last;
    await store.saveTrust(previous, true);
    expect(services.sourceTrust(previous), SourceModuleTrust.allowed);
    await change(
      () => files.writeAtomic(
        'sources/community/one.js',
        'module.exports = { search() { return []; } };',
      ),
      () => !store.isCurrent(previous),
    );
    expect(await store.trustFor(store.modules.last), isNull);
    expect(
      services.sourceTrust(store.modules.last),
      SourceModuleTrust.undecided,
    );
    expect(store.isCurrent(builtIn), isTrue);
    await change(
      () => files.writeAtomic(
        'sources/community/manifest.json',
        _manifest([
          {..._entry('first', 'one.js'), 'displayName': 'new label'},
        ]),
      ),
      () => registry.getSourceProvider('first')?.displayName == 'new label',
    );
    expect(registry.getSourceProvider('second'), isNull);
    final revision = services.sourceRevision;
    await services.reloadSourcePackages();
    expect(services.sourceRevision, revision);
    await change(() async {
      await Directory(files.pathFor('sources/community'))
          .delete(recursive: true);
    }, () => registry.getSourceProvider('first') == null);
    expect(registry.allSources, hasLength(8));
  }, skip: !Platform.isLinux && !Platform.isWindows && !Platform.isAndroid);

  test(
    'legacy JSON imports migrate once and can be updated and removed on disk',
    () async {
      final item = {..._entry('old', 'module.exports = {};'), 'version': '1'};
      await files.writeAtomic(
        'source-modules/index.json',
        jsonEncode({
          'format': 'anishka.source-modules',
          'version': 1,
          'modules': [item],
        }),
      );
      final store = await open();
      expect(await files.read('source-modules/index.json'), isNull);
      expect(await files.read('sources/old/old.js'), item['script']);
      expect(store.importedModules.single.id, 'old');
      final module = SourceModule.fromJson({...item, 'version': '2'});
      await store.install(module);
      expect(store.isCurrent(module), isTrue);
      await store.saveTrust(module, true);
      await store.remove('old');
      expect(await store.trustFor(module), isNull);
      expect(await files.listSourcePackages(), ['anishka']);
      expect((await open()).installedModules, isEmpty);
    },
  );
}

String _manifest(List<Map<String, Object>> modules) => jsonEncode({
  'format': 'anishka.source-package',
  'version': 1,
  'id': 'community',
  'name': 'community',
  'packageVersion': '1.0.0',
  'modules': modules,
});

Map<String, Object> _entry(String id, String script) => {
  'abi': 1,
  'id': id,
  'displayName': id,
  'version': '1',
  'hosts': ['example.org'],
  'script': script,
};
