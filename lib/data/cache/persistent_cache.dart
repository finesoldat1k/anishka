// Disk-backed cache for API responses (offline-first).
//
// JSON payloads are persisted to `shared_preferences` with a TTL so fresh API
// responses can be reused across restarts without a network request.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A single cached API response.
class PersistentCacheEntry {
  const PersistentCacheEntry({
    required this.value,
    required this.expiresAt,
    required this.createdAt,
  });

  final String value; // JSON-encoded string
  final DateTime expiresAt;
  final DateTime createdAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  Map<String, dynamic> toJson() => {
    'value': value,
    'expiresAt': expiresAt.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
  };

  static PersistentCacheEntry fromJson(Map<String, dynamic> json) {
    final expiresAt = DateTime.parse(json['expiresAt'] as String);
    return PersistentCacheEntry(
      value: json['value'] as String,
      expiresAt: expiresAt,
      // Entries written by older app versions have no createdAt; expiry is
      // the closest available approximation of their age.
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ?? expiresAt,
    );
  }
}

/// Persistent (disk) layer for API responses.
///
/// Keys are namespaced internally so they never collide with
/// `ServiceSettingsStore` or other `shared_preferences` entries.
/// Mutations on one instance run in call order, including eviction and clears.
/// A failed mutation is returned to its caller without blocking the queue.
class PersistentCache {
  PersistentCache(this._prefs, {this.maxEntries = 400});

  final SharedPreferences _prefs;
  Future<void> _pending = Future.value();
  int _pendingClears = 0;

  /// Maximum number of entries kept on disk.
  final int maxEntries;

  static const String _prefix = 'anishka_cache:';

  String _key(String key) => '$_prefix$key';

  /// Decodes a fresh value; missing, expired, or incompatible payloads return null.
  T? read<T>(String key, T Function(dynamic json) decoder) {
    final entry = readEntry(key);
    if (entry == null) return null;
    try {
      return decoder(jsonDecode(entry.value));
    } catch (_) {
      return null;
    }
  }

  /// Reads a fresh entry with its original expiry; malformed values are misses.
  /// Pending clears hide old entries immediately, even while waiting for writes.
  PersistentCacheEntry? readEntry(String key) {
    if (_pendingClears > 0) return null;
    final entry = _decode(_prefs.get(_key(key)));
    if (entry == null || entry.isExpired) return null;
    return entry;
  }

  /// Queues a JSON payload and evicts old entries before the next mutation.
  /// The TTL starts when called, so waiting in the queue cannot extend freshness.
  Future<void> writeRaw(String key, String jsonValue, Duration ttl) async {
    final now = DateTime.now();
    final entry = PersistentCacheEntry(
      value: jsonValue,
      expiresAt: now.add(ttl),
      createdAt: now,
    );
    await _mutate(() async {
      await _store(_key(key), jsonEncode(entry.toJson()));
      await _enforceSizeCap();
    });
  }

  /// Removes one key after preceding writes have settled.
  Future<void> remove(String key) => _mutate(() async {
    await _remove(_key(key));
  });

  /// Removes matching logical keys, excluding the internal storage prefix.
  /// Includes preceding writes and leaves mutations requested afterward intact.
  Future<void> removeWhere(bool Function(String key) predicate) =>
      _mutate(() async {
        final keys = _prefs.getKeys().where((k) {
          if (!k.startsWith(_prefix)) return false;
          return predicate(k.substring(_prefix.length));
        }).toList();
        for (final key in keys) {
          await _remove(key);
        }
      });

  /// Clears cache entries in queue order, preserving unrelated preferences.
  /// Disk hits are disabled until all requested clears settle, including failures.
  Future<void> clear() {
    _pendingClears++;
    return removeWhere((_) => true).whenComplete(() {
      _pendingClears--;
    });
  }

  /// Serializes whole mutations so slow commits and eviction cannot race.
  /// Only the queue tail absorbs errors; each caller still receives its failure.
  Future<void> _mutate(Future<void> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> _store(String key, String value) async {
    if (!await _prefs.setString(key, value)) {
      throw StateError('Не удалось сохранить запись дискового кэша.');
    }
  }

  Future<void> _remove(String key) async {
    if (!await _prefs.remove(key)) {
      throw StateError('Не удалось удалить запись дискового кэша.');
    }
  }

  /// Stored cache keys, including stale values not yet removed by cleanup.
  int get count {
    return _prefs.getKeys().where((k) => k.startsWith(_prefix)).length;
  }

  PersistentCacheEntry? _decode(Object? raw) {
    if (raw is! String) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return PersistentCacheEntry.fromJson(
        decoded.map((key, value) => MapEntry(key.toString(), value)),
      );
    } catch (_) {
      return null;
    }
  }

  /// Drops corrupt/expired values and the oldest live entries above the cap.
  /// Runs inside the write mutation so selected victims cannot be rewritten.
  Future<void> _enforceSizeCap() async {
    // `shared_preferences` does not expose sizes, so we cap by count and
    // evict the oldest entries (by creation time) first.
    final cap = maxEntries < 1 ? 1 : maxEntries;
    final storageKeys = _prefs
        .getKeys()
        .where((k) => k.startsWith(_prefix))
        .toList();
    if (storageKeys.length <= cap) return;

    final alive = <({String key, DateTime createdAt})>[];
    for (final storageKey in storageKeys) {
      final entry = _decode(_prefs.get(storageKey));
      if (entry == null || entry.isExpired) {
        await _remove(storageKey);
        continue;
      }
      alive.add((key: storageKey, createdAt: entry.createdAt));
    }

    final excess = alive.length - cap;
    if (excess <= 0) return;

    alive.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    for (var i = 0; i < excess; i++) {
      await _remove(alive[i].key);
    }
  }
}
