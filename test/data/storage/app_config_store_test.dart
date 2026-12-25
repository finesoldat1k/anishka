import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/storage/app_config_store.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:flutter_test/flutter_test.dart';

const _volumeKey = 'anishka.playback.volume.v1';
const _usageKey = 'anishka.sources.video.usage.v1';
const _orderKey = 'anishka.sources.video.order.v1';
const _themeKey = 'anishka.appearance.theme.v1';

void main() {
  late _Files files;
  late AppConfigStore store;

  setUp(() async {
    files = _Files();
    store = await AppConfigStore.open(
      files: files,
      themeIds: const {'graphite'},
    );
    files.writes.clear();
  });
  tearDown(() => store.dispose());

  test('takes ownership of map values before saving asynchronously', () async {
    final usage = {'kodik': 1};

    final saving = store.setValue(_usageKey, usage);
    usage['kodik'] = -1;
    usage['yani'] = 2;

    expect(store.getValue(_usageKey), {'kodik': 1});
    expect(await saving, isTrue);
    expect(_settings(files)['sources']['videoUsage'], {'kodik': 1});
  });

  test('takes ownership of list values before saving asynchronously', () async {
    final order = ['kodik'];

    final saving = store.setValue(_orderKey, order);
    order.add('yani');

    expect(store.getValue(_orderKey), ['kodik']);
    expect(await saving, isTrue);
    expect(_settings(files)['sources']['videoOrder'], ['kodik']);
  });

  test('read maps are immutable snapshots', () async {
    await store.setValue(_usageKey, {'kodik': 1});
    final snapshot = store.getValue(_usageKey) as Map;

    expect(() => snapshot['kodik'] = -1, throwsUnsupportedError);
    await store.setValue(_usageKey, {'yani': 2});

    expect(snapshot, {'kodik': 1});
    expect(store.getValue(_usageKey), {'yani': 2});
  });

  test('read lists are immutable snapshots', () async {
    await store.setValue(_orderKey, ['kodik']);
    final snapshot = store.getValue(_orderKey) as List;

    expect(() => snapshot.add('yani'), throwsUnsupportedError);
    await store.setValue(_orderKey, ['yani']);

    expect(snapshot, ['kodik']);
    expect(store.getValue(_orderKey), ['yani']);
  });

  test('migration does not retain externally owned collections', () async {
    final usage = {'kodik': 1};
    final migrated = await AppConfigStore.open(
      files: _Files(),
      themeIds: const {'graphite'},
      migrate: () async => {
        'sources': {'videoUsage': usage},
      },
    );
    addTearDown(migrated.dispose);

    usage['kodik'] = -1;

    expect(migrated.getValue(_usageKey), {'kodik': 1});
  });

  test('unchanged scalars do not write or notify', () async {
    var notifications = 0;
    store.addListener(() => notifications++);
    final original = files.contents['config.json'];

    expect(await store.setValue(_volumeKey, 100.0), isTrue);
    expect(await store.resetValue(_volumeKey), isTrue);

    expect(files.writes, isEmpty);
    expect(files.contents['config.json'], original);
    expect(notifications, 0);
  });

  test('equal maps and lists do not write again', () async {
    await store.setValue(_usageKey, {'kodik': 1, 'yani': 2});
    await store.setValue(_orderKey, ['kodik', 'yani']);
    files.writes.clear();

    expect(await store.setValue(_usageKey, {'yani': 2, 'kodik': 1}), isTrue);
    expect(await store.setValue(_orderKey, ['kodik', 'yani']), isTrue);

    expect(files.writes, isEmpty);
  });

  test('list order remains significant', () async {
    await store.setValue(_orderKey, ['kodik', 'yani']);
    files.writes.clear();

    expect(await store.setValue(_orderKey, ['yani', 'kodik']), isTrue);

    expect(files.writes, hasLength(1));
    expect(_settings(files)['sources']['videoOrder'], ['yani', 'kodik']);
  });

  test('unchanged values wait for an in-flight save', () async {
    final gate = Completer<void>();
    files.beforeWrite = (_, _) => gate.future;
    final saving = store.setValue(_volumeKey, 25.0);
    await pumpEventQueue();
    var completed = false;
    final unchanged = store.setValue(_volumeKey, 25.0)
      ..then((_) => completed = true);
    await pumpEventQueue();

    expect(completed, isFalse);
    gate.complete();
    expect(await saving, isTrue);
    expect(await unchanged, isTrue);
    expect(files.writes, hasLength(1));
  });

  test('unchanged values share a failed in-flight save', () async {
    final gate = Completer<void>();
    final error = StateError('disk unavailable');
    files.beforeWrite = (_, _) async {
      await gate.future;
      throw error;
    };
    final saving = store.setValue(_volumeKey, 25.0);
    await pumpEventQueue();
    final unchanged = store.setValue(_volumeKey, 25.0);
    gate.complete();

    expect(await saving, isFalse);
    expect(await unchanged, isFalse);
    expect(store.saveError, same(error));
    expect(files.writes, hasLength(1));
  });

  test('the same value can retry a previously failed save', () async {
    final error = StateError('disk unavailable');
    files.beforeWrite = (_, _) async => throw error;

    expect(await store.setValue(_volumeKey, 25.0), isFalse);
    expect(store.saveError, same(error));
    expect(_settings(files)['playback']['volume'], 100.0);
    files.beforeWrite = null;

    expect(await store.setValue(_volumeKey, 25.0), isTrue);
    expect(store.saveError, isNull);
    expect(_settings(files)['playback']['volume'], 25.0);
    expect(files.writes, hasLength(2));
  });

  test(
    'synchronous changes produce one write with the latest settings',
    () async {
      var notifications = 0;
      store.addListener(() => notifications++);
      final saves = [
        for (var volume = 1; volume <= 50; volume++)
          store.setValue(_volumeKey, volume.toDouble()),
        store.setValue(_usageKey, {'kodik': 1}),
      ];

      expect(await Future.wait(saves), everyElement(isTrue));

      expect(files.writes, hasLength(1));
      expect(_settings(files)['playback']['volume'], 50.0);
      expect(_settings(files)['sources']['videoUsage'], {'kodik': 1});
      expect(notifications, 1);
    },
  );

  test(
    'changes during a write are combined into one subsequent write',
    () async {
      final gate = Completer<void>();
      files.beforeWrite = (_, _) => gate.future;
      final first = store.setValue(_volumeKey, 10.0);
      await pumpEventQueue();
      final second = store.setValue(_volumeKey, 20.0);
      final third = store.setValue(_volumeKey, 30.0);
      files.beforeWrite = null;
      gate.complete();

      expect(await Future.wait([first, second, third]), everyElement(isTrue));

      expect(files.writes, hasLength(2));
      expect(
        files.writes.map(
          (write) => jsonDecode(write.$2)['settings']['playback']['volume'],
        ),
        [10.0, 30.0],
      );
      expect(_settings(files)['playback']['volume'], 30.0);
    },
  );

  test('flush waits for saves started by a completion listener', () async {
    final gate = Completer<void>();
    var addedSave = false;
    store.addListener(() {
      if (addedSave) return;
      addedSave = true;
      files.beforeWrite = (_, _) => gate.future;
      unawaited(store.setValue(_volumeKey, 20.0));
    });
    unawaited(store.setValue(_volumeKey, 10.0));
    var flushed = false;
    final flushing = store.flush()..then((_) => flushed = true);
    await pumpEventQueue();

    expect(files.writes, hasLength(2));
    expect(flushed, isFalse);
    gate.complete();
    await flushing;
    expect(_settings(files)['playback']['volume'], 20.0);
  });

  test(
    'flush waits for an active import and exposes its committed settings',
    () async {
      final root = jsonDecode(await store.exportJson()) as Map;
      root['settings']['playback']['volume'] = 35.0;
      final candidate = jsonEncode(root);
      final gate = Completer<void>();
      files.beforeWrite = (name, _) async {
        if (name == 'config.json') await gate.future;
      };
      final importing = store.importJson(
        candidate,
        themeIds: const {'graphite'},
      );
      await pumpEventQueue();
      var flushed = false;
      final flushing = store.flush()..then((_) => flushed = true);
      await pumpEventQueue();

      expect(flushed, isFalse);
      expect(await store.setValue(_volumeKey, 99.0), isFalse);
      gate.complete();
      await importing;
      await flushing;
      expect(store.getValue(_volumeKey), 35.0);
      expect(files.contents['config.json'], candidate);
    },
  );

  test('flush reports the most recent save error', () async {
    final error = StateError('disk unavailable');
    files.beforeWrite = (_, _) async => throw error;
    expect(await store.setValue(_volumeKey, 25.0), isFalse);

    await expectLater(store.flush(), throwsA(same(error)));
  });

  test(
    'flush follows another import started by a completion listener',
    () async {
      final root = jsonDecode(await store.exportJson()) as Map;
      root['settings']['playback']['volume'] = 10.0;
      final firstCandidate = jsonEncode(root);
      root['settings']['playback']['volume'] = 20.0;
      final secondCandidate = jsonEncode(root);
      final gate = Completer<void>();
      files.beforeWrite = (_, contents) async {
        if (contents == secondCandidate) await gate.future;
      };
      Future<void>? secondImport;
      store.addListener(() {
        secondImport ??= store.importJson(
          secondCandidate,
          themeIds: const {'graphite'},
        );
      });

      final firstImport = store.importJson(
        firstCandidate,
        themeIds: const {'graphite'},
      );
      var flushed = false;
      final flushing = store.flush()..then((_) => flushed = true);
      await firstImport;
      await pumpEventQueue();

      expect(store.importing, isTrue);
      expect(flushed, isFalse);
      gate.complete();
      await secondImport;
      await flushing;
      expect(store.importing, isFalse);
      expect(store.getValue(_volumeKey), 20.0);
      expect(files.contents['config.json'], secondCandidate);
    },
  );

  test('import retains themes available before waiting for writes', () async {
    final original = await store.exportJson();
    final root = jsonDecode(original) as Map;
    root['settings']['appearance']['themeId'] = 'custom-available';
    final candidate = jsonEncode(root);
    final themeIds = {'graphite', 'custom-available'};

    final importing = store.importJson(candidate, themeIds: themeIds);
    themeIds.remove('custom-available');
    await importing;

    expect(store.getValue(_themeKey), 'custom-available');
    expect(files.contents['config.json'], candidate);
    expect(files.contents['config.json.bak'], original);
    expect(store.importing, isFalse);
  });

  test('import rejects themes added to the input set during a write', () async {
    final original = await store.exportJson();
    final root = jsonDecode(original) as Map;
    root['settings']['appearance']['themeId'] = 'custom-missing';
    final candidate = jsonEncode(root);
    final themeIds = {'graphite'};
    final entered = Completer<void>();
    final release = Completer<void>();
    files.beforeWrite = (name, _) async {
      if (name == 'config.json.bak') {
        entered.complete();
        await release.future;
      }
    };

    final importing = store.importJson(candidate, themeIds: themeIds);
    final rejected = expectLater(importing, throwsFormatException);
    await entered.future;
    themeIds.add('custom-missing');
    release.complete();
    await rejected;

    expect(store.getValue(_themeKey), 'graphite');
    expect(files.contents['config.json'], original);
    expect(files.contents['config.json.bak'], original);
    expect(store.importing, isFalse);
    expect(store.saveError, isNull);
  });

  test('imported collection values remain immutable', () async {
    final root = jsonDecode(await store.exportJson()) as Map;
    root['settings']['sources']['videoUsage'] = {'kodik': 1};

    await store.importJson(jsonEncode(root), themeIds: const {'graphite'});
    final usage = store.getValue(_usageKey) as Map;
    final order = store.getValue(_orderKey) as List;

    expect(() => usage['kodik'] = -1, throwsUnsupportedError);
    expect(() => order.add('kodik'), throwsUnsupportedError);
    expect(store.getValue(_usageKey), {'kodik': 1});
  });

  test('invalid settings cannot change memory or schedule a write', () async {
    expect(() => store.setValue(_volumeKey, -1), throwsArgumentError);
    expect(() => store.setValue(_usageKey, {'kodik': -1}), throwsArgumentError);
    expect(
      () => store.setValue(_orderKey, ['kodik', 'kodik']),
      throwsArgumentError,
    );
    expect(() => store.setValue('unknown', true), throwsArgumentError);

    expect(store.getValue(_volumeKey), 100.0);
    expect(store.getValue(_usageKey), isEmpty);
    expect(store.getValue(_orderKey), isEmpty);
    expect(files.writes, isEmpty);
  });
}

Map<String, dynamic> _settings(_Files files) =>
    (jsonDecode(files.contents['config.json']!)
            as Map<String, dynamic>)['settings']
        as Map<String, dynamic>;

class _Files implements AppDataFiles {
  final contents = <String, String>{};
  final writes = <(String, String)>[];
  Future<void> Function(String name, String contents)? beforeWrite;

  @override
  String get directory => 'memory';
  @override
  bool get isVirtual => true;
  @override
  String pathFor(String name) => '$directory/$name';
  @override
  Future<String?> read(String name, {int maxBytes = 8 * 1024 * 1024}) async =>
      contents[name];
  @override
  Future<void> writeAtomic(String name, String text) async {
    writes.add((name, text));
    await beforeWrite?.call(name, text);
    contents[name] = text;
  }

  @override
  Future<void> delete(String name) async => contents.remove(name);
  @override
  Future<List<String>> listLibraryAnime() async => const [];

  @override
  Future<List<String>> listThemes() async => [];
  @override
  Stream<void> watchThemes() => const Stream.empty();
}
