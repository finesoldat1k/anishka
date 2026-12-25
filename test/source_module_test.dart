import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/services/source_modules/js_source_provider.dart';
import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';
import 'package:anishka/data/services/source_modules/source_module_store.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('module fingerprint changes with code and network policy', () {
    final original = _module();
    final changedScript = SourceModule(
      id: original.id,
      displayName: original.displayName,
      version: original.version,
      hosts: original.hosts,
      script: '${original.script}\n// changed',
    );
    final changedHost = SourceModule(
      id: original.id,
      displayName: original.displayName,
      version: original.version,
      hosts: const ['other.example'],
      script: original.script,
    );

    expect(changedScript.fingerprint, isNot(original.fingerprint));
    expect(changedHost.fingerprint, isNot(original.fingerprint));
  });

  test(
    'store persists modules and only reuses trust for the same fingerprint',
    () async {
      final files = _MemoryFiles();
      final firstStore = SourceModuleStore(files);
      await firstStore.initialize();
      final original = _module();
      await firstStore.install(original);
      await firstStore.saveTrust(original, true);

      final reloaded = SourceModuleStore(files);
      await reloaded.initialize();
      expect(reloaded.modules.single.id, original.id);
      expect(await reloaded.trustFor(original), isTrue);

      final changed = SourceModule(
        id: original.id,
        displayName: original.displayName,
        version: original.version,
        hosts: original.hosts,
        script: '${original.script}\n// update',
      );
      expect(await reloaded.trustFor(changed), isNull);
      await reloaded.saveTrust(changed, false);
      expect(await reloaded.trustFor(changed), isFalse);
    },
  );

  test('store imports and removes a module and its trust decision', () async {
    final files = _MemoryFiles();
    final store = SourceModuleStore(files);
    final imported = await store.installJson(jsonEncode(_module().toJson()));
    expect(store.modules.single.id, imported.id);
    await store.saveTrust(imported, true);
    expect(await store.trustFor(imported), isTrue);

    await store.remove(imported.id);

    expect(store.modules, isEmpty);
    expect(await store.trustFor(imported), isNull);
  });

  test('concurrent package and decision writes survive a reload', () async {
    final files = _MemoryFiles();
    final store = SourceModuleStore(files);
    final a = _module(id: 'a');
    final b = _module(id: 'b');
    await Future.wait([store.install(b), store.install(a)]);
    await Future.wait([store.saveTrust(a, true), store.saveTrust(b, false)]);
    final loaded = SourceModuleStore(files);
    expect(await Future.wait([loaded.trustFor(a), loaded.trustFor(b)]), [
      true,
      false,
    ]);
    expect(loaded.modules.map((module) => module.id), ['a', 'b']);
  });

  test(
    'removing a package during the consent dialog prevents a late launch',
    () async {
      final store = SourceModuleStore(_MemoryFiles());
      final module = _module();
      await store.install(module);
      final executor = _FakeExecutor();
      final manager = JsSourceModuleManager(store: store, executor: executor);
      final opened = Completer<void>();
      final decision = Completer<bool>();
      manager.trustPrompt = (_) {
        opened.complete();
        return decision.future;
      };
      final provider = JsSourceModuleProvider(module: module, manager: manager);
      final pending = Future.wait([
        provider.search('one'),
        provider.search('two'),
      ]);
      await opened.future;
      await store.remove(module.id);
      decision.complete(true);
      expect(await pending, everyElement(isEmpty));
      expect(await store.trustFor(module), isNull);
      expect(executor.operations, isEmpty);
    },
  );

  test(
    'the package byte limit and exact script text survive JSON import',
    () async {
      final store = SourceModuleStore(_MemoryFiles());
      final json = _module().toJson();
      final script = '  ${json['script']}\n';
      final installed = await store.installJson(
        jsonEncode({...json, 'script': script}),
      );
      expect(installed.script, script);
      expect(installed.fingerprint, isNot(_module().fingerprint));
      await expectLater(
        store.installJson(jsonEncode({...json, 'script': 'я' * 140000})),
        throwsFormatException,
      );
      expect(store.modules.single, same(installed));
    },
  );

  test(
    'bad episodes and nested variants cannot discard good playback data',
    () async {
      final store = SourceModuleStore(_MemoryFiles());
      final module = _module();
      await store.setBundledModules([module]);
      final executor = _FakeExecutor();
      final provider = JsSourceModuleProvider(
        module: module,
        manager: JsSourceModuleManager(store: store, executor: executor),
      );
      executor.result = {
        'id': 'test',
        'title': 'test',
        'episodes': [
          {'ordinal': 0},
          {'ordinal': 1, 'hls720': 'https://cdn.example/1.mp4'},
          {'ordinal': 2, 'hls720': 'broken'},
        ],
      };
      expect((await provider.getSource('test'))?.episodes.single.ordinal, 1);
      executor.result = {'url': 'file:///tmp/broken'};
      expect(await provider.getSource('test'), isNull);
      expect(await provider.resolveStream('test'), isNull);
      executor.result = {
        'url': 'https://cdn.example/1.mp4',
        'variants': {
          '720': {
            'url': 'https://cdn.example/1.mp4',
            'variants': {
              '480': {'url': 'https://cdn.example/480.mp4'},
            },
          },
          '1080': {'url': 'broken'},
        },
      };
      final resolved = await provider.resolveStream('test');
      expect(resolved?.variants.keys, ['720']);
      expect(resolved?.variants['720']?.variants, isEmpty);
    },
  );

  test(
    'app services expose module metadata and gate providers on runtime',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SourceModuleStore(_MemoryFiles());
      await store.initialize();
      await store.setBundledModules([_module(id: 'bundled')]);
      final services = AppServices(prefs: prefs, sourceModules: store);
      addTearDown(services.dispose);

      expect(services.availableSourceModules.map((item) => item.id), [
        'bundled',
      ]);
      expect(
        services.allSources.map((provider) => provider.id),
        services.canRunSourceModules ? ['bundled'] : isEmpty,
      );

      final package = jsonEncode(
        SourceModule(
          id: 'community',
          displayName: 'community',
          version: '1',
          hosts: const ['community.example'],
          script: 'module.exports = { search() { return []; } };',
        ).toJson(),
      );
      if (services.canRunSourceModules) {
        await services.installSourceModule(package);
        expect(services.availableSourceModules.map((item) => item.id), [
          'bundled',
          'community',
        ]);
        expect(services.allSources.map((provider) => provider.id), [
          'bundled',
          'community',
        ]);
      } else {
        await expectLater(
          services.installSourceModule(package),
          throwsA(isA<UnsupportedError>()),
        );
        expect(services.allSources, isEmpty);
      }
    },
  );

  test('modules reject imports and non-https hosts', () {
    expect(
      () => SourceModule(
        id: 'bad',
        displayName: 'bad',
        version: '1',
        hosts: const ['example.org'],
        script: 'import x from "x";',
      ),
      throwsFormatException,
    );
    expect(
      () => SourceModule(
        id: 'bad',
        displayName: 'bad',
        version: '1',
        hosts: const ['http://example.org'],
        script: 'module.exports = {};',
      ),
      throwsFormatException,
    );
  });

  test('provider asks once and asks again after a script update', () async {
    final files = _MemoryFiles();
    final store = SourceModuleStore(files);
    await store.initialize();
    final executor = _FakeExecutor();
    final manager = JsSourceModuleManager(store: store, executor: executor);
    var prompts = 0;
    manager.trustPrompt = (_) async {
      prompts++;
      return true;
    };
    final original = _module();
    await store.install(original);
    final provider = JsSourceModuleProvider(module: original, manager: manager);

    expect(await provider.search('anime'), hasLength(1));
    expect(await provider.search('anime'), hasLength(1));
    final source = await provider.getSource('source-1');
    final stream = await provider.resolveStream('source-1', ordinal: 1);
    expect(source?.providerId, original.id);
    expect(source?.title, 'example');
    expect(stream?.url, 'https://cdn.example.org/video.m3u8');
    expect(stream?.kind, StreamKind.hls);
    expect(prompts, 1);
    expect(executor.operations, [
      'search',
      'search',
      'getSource',
      'resolveStream',
    ]);

    final changed = SourceModule(
      id: original.id,
      displayName: original.displayName,
      version: original.version,
      hosts: original.hosts,
      script: '${original.script}\n// changed',
    );
    await store.install(changed);
    final updatedProvider = JsSourceModuleProvider(
      module: changed,
      manager: manager,
    );
    expect(await updatedProvider.search('anime'), hasLength(1));
    expect(prompts, 2);
  });

  test('denied trust is persisted and prevents execution', () async {
    final files = _MemoryFiles();
    final store = SourceModuleStore(files);
    await store.initialize();
    final executor = _FakeExecutor();
    final manager = JsSourceModuleManager(store: store, executor: executor);
    var prompts = 0;
    manager.trustPrompt = (_) async {
      prompts++;
      return false;
    };
    final module = _module();
    await store.install(module);
    final provider = JsSourceModuleProvider(module: module, manager: manager);

    expect(await provider.search('anime'), isEmpty);
    expect(await provider.search('anime'), isEmpty);
    expect(prompts, 1);
    expect(executor.operations, isEmpty);
  });

  test('missing trust prompt fails closed without saving a decision', () async {
    final files = _MemoryFiles();
    final store = SourceModuleStore(files);
    final executor = _FakeExecutor();
    final manager = JsSourceModuleManager(store: store, executor: executor);
    final module = _module();
    await store.install(module);
    final provider = JsSourceModuleProvider(module: module, manager: manager);

    expect(await provider.search('anime'), isEmpty);
    expect(await store.trustFor(module), isNull);
    expect(executor.operations, isEmpty);
  });
}

SourceModule _module({String id = 'example'}) => SourceModule(
  id: id,
  displayName: id,
  version: '1',
  hosts: const ['example.org'],
  script: 'module.exports = { search() { return []; } };',
);

class _FakeExecutor implements SourceModuleExecutor {
  final operations = <String>[];
  Object? result;

  @override
  Future<Object?> execute(
    SourceModule module,
    String operation,
    Map<String, dynamic> payload,
    SourceModuleHttpRequest request,
  ) async {
    operations.add(operation);
    if (result != null) return result;
    if (operation == 'getSource') {
      return {
        'id': payload['sourceId'],
        'title': 'example',
        'episodes': const <Object>[],
      };
    }
    if (operation == 'resolveStream') {
      return {
        'url': 'https://cdn.example.org/video.m3u8',
        'kind': 'hls',
        'quality': '720',
      };
    }
    return [
      {
        'id': 'source-1',
        'title': 'example',
        'episodes': <Map<String, Object>>[],
      },
    ];
  }
}

class _MemoryFiles implements AppDataFiles {
  final values = <String, String>{};

  @override
  String get directory => 'memory';

  @override
  bool get isVirtual => true;

  @override
  String pathFor(String name) => '$directory/$name';

  @override
  Future<String?> read(String name, {int maxBytes = 8 * 1024 * 1024}) async {
    final value = values[name];
    if (value != null && utf8.encode(value).length > maxBytes) {
      throw const FormatException('too large');
    }
    return value;
  }

  @override
  Future<void> writeAtomic(String name, String contents) async {
    values[name] = contents;
  }

  @override
  Future<void> delete(String name) async {
    values.remove(name);
  }

  @override
  Future<List<String>> listLibraryAnime() async => const [];

  @override
  Future<List<String>> listThemes() async => const [];

  @override
  Stream<void> watchThemes() => const Stream.empty();
}
