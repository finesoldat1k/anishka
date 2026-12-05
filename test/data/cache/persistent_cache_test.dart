import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/cache/persistent_cache.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ttl = Duration(hours: 1);
const _prefix = 'anishka_cache:';

void main() {
  group('PersistentCache mutation ordering', () {
    late _Preferences preferences;
    late PersistentCache cache;

    setUp(() {
      preferences = _Preferences();
      cache = PersistentCache(preferences);
    });

    test(
      'an earlier slow write cannot overwrite a later value on disk',
      () async {
        final gate = _blockFirstWrite(preferences);
        final old = cache.writeRaw('key', '"old"', _ttl);
        await pumpEventQueue();
        final fresh = cache.writeRaw('key', '"fresh"', _ttl);

        gate.complete();
        await Future.wait([old, fresh]);

        expect(_diskValue(preferences, 'key'), '"fresh"');
        expect(cache.read<String>('key', (json) => json as String), 'fresh');
      },
    );

    test(
      'clear waits for an earlier write and preserves unrelated preferences',
      () async {
        preferences.values['appearance'] = 'theme';
        preferences.persisted['appearance'] = 'theme';
        final gate = _blockFirstWrite(preferences);
        final writing = cache.writeRaw('key', '"old"', _ttl);
        await pumpEventQueue();
        final clearing = cache.clear();

        gate.complete();
        await Future.wait([writing, clearing]);

        expect(preferences.persisted, {'appearance': 'theme'});
        expect(cache.count, 0);
      },
    );

    test('a write requested after clear survives it', () async {
      final gate = _blockFirstWrite(preferences);
      final old = cache.writeRaw('old', '"old"', _ttl);
      await pumpEventQueue();
      final clearing = cache.clear();
      final fresh = cache.writeRaw('fresh', '"fresh"', _ttl);

      gate.complete();
      await Future.wait([old, clearing, fresh]);

      expect(preferences.persisted.keys, ['${_prefix}fresh']);
      expect(_diskValue(preferences, 'fresh'), '"fresh"');
    });

    test('remove runs after an earlier write to the same key', () async {
      final gate = _blockFirstWrite(preferences);
      final writing = cache.writeRaw('key', '"value"', _ttl);
      await pumpEventQueue();
      final removing = cache.remove('key');

      gate.complete();
      await Future.wait([writing, removing]);

      expect(preferences.persisted, isEmpty);
      expect(cache.readEntry('key'), isNull);
    });

    test(
      'filtered removal includes earlier writes and preserves later ones',
      () async {
        await cache.writeRaw('other', '"keep"', _ttl);
        final gate = _blockFirstWrite(preferences);
        final old = cache.writeRaw('group:old', '"old"', _ttl);
        await pumpEventQueue();
        final removedKeys = <String>[];
        final removing = cache.removeWhere((key) {
          removedKeys.add(key);
          return key.startsWith('group:');
        });
        final fresh = cache.writeRaw('group:fresh', '"fresh"', _ttl);

        gate.complete();
        await Future.wait([old, removing, fresh]);

        expect(removedKeys, unorderedEquals(['other', 'group:old']));
        expect(
          preferences.persisted.keys,
          unorderedEquals(['${_prefix}other', '${_prefix}group:fresh']),
        );
      },
    );

    test('a failed write does not block the next queued mutation', () async {
      final error = StateError('disk unavailable');
      var failed = false;
      preferences.beforeCommit = (operation, _) async {
        if (operation == 'set' && !failed) {
          failed = true;
          throw error;
        }
      };

      final failure = expectLater(
        cache.writeRaw('key', '"failed"', _ttl),
        throwsA(same(error)),
      );
      final recovered = cache.writeRaw('key', '"recovered"', _ttl);
      await failure;
      await recovered;

      expect(_diskValue(preferences, 'key'), '"recovered"');
    });

    test(
      'a false write result is surfaced and does not block retries',
      () async {
        preferences.returnFalseForOperation = 'set';

        await expectLater(
          cache.writeRaw('key', '"failed"', _ttl),
          throwsA(isA<StateError>()),
        );
        await cache.writeRaw('key', '"recovered"', _ttl);

        expect(_diskValue(preferences, 'key'), '"recovered"');
      },
    );

    test('a failed removal does not block a later write', () async {
      await cache.writeRaw('key', '"old"', _ttl);
      final error = StateError('remove unavailable');
      preferences.beforeCommit = (operation, _) async {
        if (operation == 'remove') throw error;
      };

      await expectLater(cache.remove('key'), throwsA(same(error)));
      await cache.writeRaw('key', '"recovered"', _ttl);

      expect(_diskValue(preferences, 'key'), '"recovered"');
    });

    test(
      'a false removal result is surfaced and does not block retries',
      () async {
        await cache.writeRaw('key', '"old"', _ttl);
        preferences.returnFalseForOperation = 'remove';

        await expectLater(cache.remove('key'), throwsA(isA<StateError>()));
        expect(_diskValue(preferences, 'key'), '"old"');

        await cache.remove('key');
        expect(cache.count, 0);
      },
    );

    test(
      'eviction cannot remove a newer rewrite of a previously selected victim',
      () async {
        preferences = _Preferences({
          '${_prefix}a': _entry('"a"', createdAt: DateTime(2020, 1, 1)),
          '${_prefix}b': _entry('"b"', createdAt: DateTime(2020, 1, 2)),
        });
        cache = PersistentCache(preferences, maxEntries: 1);
        final gate = Completer<void>();
        preferences.beforeCommit = (operation, key) async {
          if (operation == 'remove' && key == '${_prefix}a') await gate.future;
        };
        final first = cache.writeRaw('c', '"c"', _ttl);
        await pumpEventQueue();
        final rewrite = cache.writeRaw('b', '"fresh b"', _ttl);

        gate.complete();
        await Future.wait([first, rewrite]);

        expect(cache.count, 1);
        expect(preferences.persisted.keys, ['${_prefix}b']);
        expect(_diskValue(preferences, 'b'), '"fresh b"');
      },
    );

    test(
      'wrong preference types are cache misses and can be evicted',
      () async {
        preferences = _Preferences({
          '${_prefix}integer': 42,
          '${_prefix}list': ['invalid'],
          'appearance': true,
        });
        cache = PersistentCache(preferences, maxEntries: 1);

        expect(cache.readEntry('integer'), isNull);
        expect(cache.readEntry('list'), isNull);
        await cache.writeRaw('fresh', '"fresh"', _ttl);

        expect(cache.count, 1);
        expect(
          preferences.persisted.keys,
          unorderedEquals(['appearance', '${_prefix}fresh']),
        );
      },
    );

    test('legacy entries without creation time preserve their expiry', () {
      final expiresAt = DateTime.now().add(_ttl);
      preferences.values['${_prefix}legacy'] = jsonEncode({
        'value': '"legacy"',
        'expiresAt': expiresAt.toIso8601String(),
      });

      final entry = cache.readEntry('legacy');

      expect(entry?.value, '"legacy"');
      expect(entry?.expiresAt, expiresAt);
      expect(entry?.createdAt, expiresAt);
    });

    test('a failed clear releases read suppression for later writes', () async {
      await cache.writeRaw('key', '"old"', _ttl);
      final error = StateError('remove unavailable');
      preferences.beforeCommit = (operation, _) async {
        if (operation == 'remove') throw error;
      };

      await expectLater(cache.clear(), throwsA(same(error)));
      preferences.beforeCommit = null;
      await cache.writeRaw('key', '"recovered"', _ttl);

      expect(cache.read<String>('key', (json) => json as String), 'recovered');
    });

    test('reads stay disabled until every queued clear has settled', () async {
      await cache.writeRaw('old', '"old"', _ttl);
      final firstClear = cache.clear();
      final gate = _blockFirstWrite(preferences);
      final writing = cache.writeRaw('middle', '"middle"', _ttl);
      final secondClear = cache.clear();
      await firstClear;
      await pumpEventQueue();

      expect(preferences.values, contains('${_prefix}middle'));
      expect(cache.readEntry('middle'), isNull);
      gate.complete();
      await Future.wait([writing, secondClear]);
      await cache.writeRaw('fresh', '"fresh"', _ttl);

      expect(cache.readEntry('middle'), isNull);
      expect(cache.read<String>('fresh', (json) => json as String), 'fresh');
    });
  });

  group('UnifiedCache persistent recovery', () {
    late _Preferences preferences;
    late PersistentCache disk;
    late UnifiedCache cache;

    setUp(() {
      preferences = _Preferences({'${_prefix}key': _entry('not-json')});
      disk = PersistentCache(preferences);
      cache = UnifiedCache()..usePersistent(disk);
    });

    Future<String> read(
      Future<String> Function() loader, {
      bool refresh = false,
    }) => cache.getOrLoadPersistent<String>(
      key: 'key',
      loader: loader,
      ttl: _ttl,
      decoder: (json) => json as String,
      encoder: (value) => value,
      forceRefresh: refresh,
    );

    test(
      'corrupt-entry cleanup and network recovery form one shared load',
      () async {
        final gate = _blockRemoval(preferences);
        var calls = 0;
        Future<String> load() async => 'network ${++calls}';
        final first = read(load);
        final second = read(load);

        gate.complete();
        expect(await Future.wait([first, second]), ['network 1', 'network 1']);
        expect(calls, 1);
        expect(_diskValue(preferences, 'key'), '"network 1"');
      },
    );

    test(
      'clearing during corrupt-entry cleanup prevents late cache writes',
      () async {
        final gate = _blockRemoval(preferences);
        final pending = read(() async => 'old');

        cache.clear();
        gate.complete();
        expect(await pending, 'old');

        expect(cache.hasFresh('key'), isFalse);
        expect(disk.readEntry('key'), isNull);
        expect(preferences.persisted, isEmpty);
      },
    );

    test(
      'recovery started before a clear cannot replace a fresh response',
      () async {
        final gate = _blockRemoval(preferences);
        final oldResponse = Completer<String>();
        final freshResponse = Completer<String>();
        final old = read(() => oldResponse.future);
        cache.clear();
        final fresh = read(() => freshResponse.future, refresh: true);
        freshResponse.complete('fresh');
        gate.complete();
        expect(await fresh, 'fresh');

        oldResponse.complete('old');
        expect(await old, 'old');

        expect(cache.get<String>('key'), 'fresh');
        expect(_diskValue(preferences, 'key'), '"fresh"');
      },
    );

    test(
      'failed corrupt-entry removal still shares a successful recovery',
      () async {
        preferences.beforeCommit = (operation, _) async {
          if (operation == 'remove') throw StateError('remove unavailable');
        };
        var calls = 0;
        Future<String> load() async => 'network ${++calls}';

        expect(await Future.wait([read(load), read(load)]), [
          'network 1',
          'network 1',
        ]);
        expect(calls, 1);
        expect(_diskValue(preferences, 'key'), '"network 1"');
      },
    );

    test(
      'clearing both layers waits for a disk write already in progress',
      () async {
        preferences = _Preferences();
        disk = PersistentCache(preferences);
        cache = UnifiedCache()..usePersistent(disk);
        final gate = _blockFirstWrite(preferences);
        final loading = read(() async => 'old');
        await pumpEventQueue();

        cache.clear();
        final clearing = disk.clear();
        gate.complete();
        await Future.wait([loading, clearing]);

        expect(cache.hasFresh('key'), isFalse);
        expect(disk.readEntry('key'), isNull);
        expect(preferences.persisted, isEmpty);
      },
    );

    test(
      'reads during a queued clear cannot restore an old disk value',
      () async {
        preferences = _Preferences({'${_prefix}key': _entry('"old"')});
        disk = PersistentCache(preferences);
        cache = UnifiedCache()..usePersistent(disk);
        final gate = _blockFirstWrite(preferences);
        final writing = disk.writeRaw('busy', '"busy"', _ttl);
        await pumpEventQueue();

        cache.clear();
        final clearing = disk.clear();
        final loading = read(() async => 'fresh');
        gate.complete();
        await Future.wait([writing, clearing]);

        expect(await loading, 'fresh');
        expect(cache.get<String>('key'), 'fresh');
        expect(_diskValue(preferences, 'key'), '"fresh"');
      },
    );
  });
}

String _entry(String value, {DateTime? createdAt}) => jsonEncode({
  'value': value,
  'expiresAt': DateTime.now().add(_ttl).toIso8601String(),
  'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
});

String? _diskValue(_Preferences preferences, String key) {
  final raw = preferences.persisted['$_prefix$key'];
  return raw is String ? jsonDecode(raw)['value'] as String : null;
}

Completer<void> _blockFirstWrite(_Preferences preferences) {
  final gate = Completer<void>();
  var blocked = false;
  preferences.beforeCommit = (operation, _) async {
    if (operation == 'set' && !blocked) {
      blocked = true;
      await gate.future;
    }
  };
  return gate;
}

Completer<void> _blockRemoval(_Preferences preferences) {
  final gate = Completer<void>();
  preferences.beforeCommit = (operation, _) async {
    if (operation == 'remove') await gate.future;
  };
  return gate;
}

/// Mirrors optimistic preference reads while disk commits can complete later.
class _Preferences extends Fake implements SharedPreferences {
  _Preferences([Map<String, Object> initial = const {}])
    : values = Map.of(initial),
      persisted = Map.of(initial);

  final Map<String, Object> values;
  final Map<String, Object> persisted;
  Future<void> Function(String operation, String key)? beforeCommit;
  String? returnFalseForOperation;

  @override
  Object? get(String key) => values[key];
  @override
  String? getString(String key) => values[key] as String?;
  @override
  Set<String> getKeys() => values.keys.toSet();
  @override
  Future<bool> setString(String key, String value) async {
    values[key] = value;
    await beforeCommit?.call('set', key);
    if (returnFalseForOperation == 'set') {
      returnFalseForOperation = null;
      return false;
    }
    persisted[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    values.remove(key);
    await beforeCommit?.call('remove', key);
    if (returnFalseForOperation == 'remove') {
      returnFalseForOperation = null;
      return false;
    }
    persisted.remove(key);
    return true;
  }
}
