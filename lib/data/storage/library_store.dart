import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/utils/json_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum CollectionStatus {
  planned('в планах'),
  watching('смотрю'),
  completed('просмотрено');

  const CollectionStatus(this.label);

  final String label;

  static CollectionStatus? fromStorage(Object? value) {
    for (final status in values) {
      if (status.name == value) return status;
    }
    return null;
  }
}

/// Stored anime metadata together with collection membership and recency.
class LibraryEntry {
  const LibraryEntry({
    required this.anime,
    required this.status,
    required this.favorite,
    required this.updatedAt,
  });

  final AnimeRelease anime;
  final CollectionStatus? status;
  final bool favorite;
  final DateTime updatedAt;

  /// Copies an entry; [clearStatus] explicitly removes its collection status.
  LibraryEntry copyWith({
    AnimeRelease? anime,
    CollectionStatus? status,
    bool clearStatus = false,
    bool? favorite,
    DateTime? updatedAt,
  }) {
    return LibraryEntry(
      anime: anime ?? this.anime,
      status: clearStatus ? null : (status ?? this.status),
      favorite: favorite ?? this.favorite,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'anime': anime.toSnapshotJson(),
    'status': status?.name,
    'favorite': favorite,
    'updated_at': updatedAt.toIso8601String(),
  };

  static LibraryEntry? fromJson(Map<String, dynamic> json) {
    final animeJson = json['anime'];
    if (animeJson is! Map) return null;
    final anime = AnimeRelease.fromSnapshot(
      animeJson.map((key, value) => MapEntry(key.toString(), value)),
    ).immutableSnapshot();
    if (anime.id == 0) return null;
    return LibraryEntry(
      anime: anime,
      status: CollectionStatus.fromStorage(json['status']),
      favorite: asBool(json['favorite']),
      updatedAt: asDate(json['updated_at']) ?? DateTime.now(),
    );
  }
}

/// Last selected episode, translation, and playback position for an anime.
class WatchProgress {
  const WatchProgress({
    required this.episode,
    required this.voice,
    required this.updatedAt,
    this.positionSeconds = 0,
  });

  final int episode;
  final String voice;
  final DateTime updatedAt;
  final double positionSeconds;

  Map<String, dynamic> toJson() => {
    'episode': episode,
    'voice': voice,
    'updated_at': updatedAt.toIso8601String(),
    'position_seconds': positionSeconds,
  };

  /// Reads valid progress, rejecting invalid episode numbers and positions.
  static WatchProgress? fromJson(Map<String, dynamic> json) {
    final episode = asInt(json['episode']);
    if (episode == null || episode < 1) return null;
    final rawPosition = json['position_seconds'];
    if (rawPosition != null &&
        (rawPosition is! num ||
            !rawPosition.isFinite ||
            rawPosition < 0 ||
            rawPosition > const Duration(days: 7).inSeconds)) {
      return null;
    }
    return WatchProgress(
      episode: episode,
      voice: asString(json['voice']) ?? 'anilibria',
      updatedAt: asDate(json['updated_at']) ?? DateTime.now(),
      positionSeconds: (rawPosition as num?)?.toDouble() ?? 0,
    );
  }
}

/// A validated snapshot that can be reviewed before changing local data.
class LibraryImportSnapshot {
  const LibraryImportSnapshot({required this.entries, required this.progress});

  final Map<int, LibraryEntry> entries;
  final Map<int, WatchProgress> progress;

  int get watchingCount => entries.values
      .where((entry) => entry.status == CollectionStatus.watching)
      .length;
  int get completedCount => entries.values
      .where((entry) => entry.status == CollectionStatus.completed)
      .length;
  int get plannedCount => entries.values
      .where((entry) => entry.status == CollectionStatus.planned)
      .length;
  int get favoriteCount =>
      entries.values.where((entry) => entry.favorite).length;

  /// Validates every backup entry before any local data can be changed.
  /// Throws [FormatException] for malformed, duplicate, or inconsistent records.
  factory LibraryImportSnapshot.fromJson({
    required Object? library,
    required Object? progress,
  }) {
    if (library is! Map || progress is! Map) {
      throw const FormatException(
        'В резервной копии отсутствует библиотека или прогресс.',
      );
    }
    const categories = <String, CollectionStatus?>{
      'watching': CollectionStatus.watching,
      'completed': CollectionStatus.completed,
      'planned': CollectionStatus.planned,
      'favorites': null,
    };
    if (library.length != categories.length ||
        categories.keys.any((key) => !library.containsKey(key))) {
      throw const FormatException(
        'Ожидаются категории «смотрю», «просмотрено», «в планах» и «избранное».',
      );
    }

    final entries = <int, LibraryEntry>{};
    for (final category in categories.entries) {
      final list = library[category.key];
      if (list is! List) {
        throw FormatException('Список «${category.key}» должен быть массивом.');
      }
      final categoryIds = <int>{};
      for (final rawEntry in list) {
        if (rawEntry is! Map) {
          throw FormatException(
            'В списке «${category.key}» найдена неверная запись.',
          );
        }
        final entryJson = rawEntry.map(
          (key, value) => MapEntry(key.toString(), value),
        );
        final rawAnime = entryJson['anime'];
        if (rawAnime is! Map ||
            entryJson['favorite'] is! bool ||
            entryJson['updated_at'] is! String) {
          throw FormatException(
            'В списке «${category.key}» отсутствуют данные записи.',
          );
        }
        final animeJson = rawAnime.map(
          (key, value) => MapEntry(key.toString(), value),
        );
        final animeId = asInt(animeJson['id']);
        final shikimoriId = asInt(animeJson['shikimori_id']);
        final id = shikimoriId != null && shikimoriId > 0
            ? shikimoriId
            : animeId;
        if (id == null || id <= 0 || !categoryIds.add(id)) {
          throw FormatException(
            'В списке «${category.key}» есть повторяющаяся или неверная запись.',
          );
        }
        if (DateTime.tryParse(entryJson['updated_at'] as String) == null) {
          throw FormatException(
            'Дата записи в «${category.key}» имеет неверный формат.',
          );
        }
        if (category.key == 'favorites' && entryJson['favorite'] != true) {
          throw FormatException(
            'Флаг избранного не совпадает со списком «${category.key}».',
          );
        }
        final rawStatus = entryJson['status'];
        final validStatus =
            rawStatus == null ||
            CollectionStatus.fromStorage(rawStatus) != null;
        if ((category.value != null && rawStatus != category.value!.name) ||
            (category.key == 'favorites' && !validStatus)) {
          throw FormatException(
            'Статус записи не совпадает со списком «${category.key}».',
          );
        }
        final entry = LibraryEntry.fromJson(entryJson);
        if (entry == null) {
          throw FormatException(
            'Не удалось прочитать запись в «${category.key}».',
          );
        }
        final existing = entries[id];
        if (existing == null) {
          entries[id] = entry;
        } else {
          if (category.key == 'favorites' && existing.status != entry.status) {
            throw const FormatException(
              'Статус аниме в избранном не совпадает с библиотекой.',
            );
          }
          if (category.value != null && existing.status != null) {
            throw const FormatException(
              'Аниме указано в нескольких списках статуса.',
            );
          }
          final newer = entry.updatedAt.isAfter(existing.updatedAt);
          entries[id] = LibraryEntry(
            anime: newer ? entry.anime : existing.anime,
            status: newer && entry.status != null
                ? entry.status
                : existing.status ?? entry.status,
            favorite: existing.favorite || entry.favorite,
            updatedAt: newer ? entry.updatedAt : existing.updatedAt,
          );
        }
      }
    }

    final progressItems = <int, WatchProgress>{};
    for (final item in progress.entries) {
      final id = int.tryParse(item.key.toString());
      if (id == null || id <= 0 || item.value is! Map) {
        throw const FormatException(
          'В резервной копии найдена неверная запись прогресса.',
        );
      }
      final progressJson = (item.value as Map).map(
        (key, value) => MapEntry(key.toString(), value),
      );
      if (progressJson['voice'] is! String ||
          (progressJson['voice'] as String).length > 128) {
        throw const FormatException(
          'В резервной копии найдена неверная озвучка.',
        );
      }
      if (progressJson['updated_at'] is! String ||
          DateTime.tryParse(progressJson['updated_at'] as String) == null) {
        throw const FormatException(
          'В резервной копии найдена неверная дата прогресса.',
        );
      }
      final savedProgress = WatchProgress.fromJson(progressJson);
      if (savedProgress == null) {
        throw const FormatException(
          'В резервной копии найден неверный прогресс просмотра.',
        );
      }
      progressItems[id] = savedProgress;
    }

    return LibraryImportSnapshot(
      entries: Map.unmodifiable(entries),
      progress: Map.unmodifiable(progressItems),
    );
  }
}

/// Owns persisted collection entries and playback progress.
///
/// Collection lists are immutable snapshots computed lazily after entry changes.
/// Playback position updates preserve those snapshots and still notify listeners.
class LibraryStore extends ChangeNotifier {
  LibraryStore(this._prefs) {
    _load();
  }

  static const _libraryKey = 'anishka.library.v1';
  static const _progressKey = 'anishka.progress.v1';

  final SharedPreferences _prefs;
  final Map<int, LibraryEntry> _entries = {};
  final Map<int, WatchProgress> _progress = {};
  _LibraryCollections? _collections;
  bool _importing = false;

  _LibraryCollections get _collectionView =>
      _collections ??= _LibraryCollections(_entries.values);

  /// Restores valid local records and migrates older temporary IDs.
  void _load() {
    var migrated = false;
    var migratedProgress = false;
    final rawLibrary = _prefs.getString(_libraryKey);
    if (rawLibrary != null && rawLibrary.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLibrary);
        final list = decoded is List ? decoded : const [];
        for (final item in list) {
          if (item is! Map) continue;
          final entry = LibraryEntry.fromJson(
            item.map((key, value) => MapEntry(key.toString(), value)),
          );
          if (entry != null) {
            // Older versions stored temporary snapshots under a negative id.
            // Re-home them under the canonical Shikimori id so favourite and
            // status lookups never depend on whether sources have loaded.
            final key = entry.anime.libraryId;
            final existing = _entries[key];
            _entries[key] = existing == null
                ? entry
                : LibraryEntry(
                    anime:
                        entry.anime.episodes.isNotEmpty ||
                            existing.anime.episodes.isEmpty
                        ? entry.anime
                        : existing.anime,
                    status: entry.status ?? existing.status,
                    favorite: entry.favorite || existing.favorite,
                    updatedAt: entry.updatedAt.isAfter(existing.updatedAt)
                        ? entry.updatedAt
                        : existing.updatedAt,
                  );
            if (key != entry.anime.id) migrated = true;
          }
        }
      } catch (_) {
        // повреждённое локальное хранилище не должно ломать запуск.
      }
    }
    if (migrated) _persistLibrary();

    final rawProgress = _prefs.getString(_progressKey);
    if (rawProgress != null && rawProgress.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawProgress);
        if (decoded is Map) {
          decoded.forEach((key, value) {
            final id = int.tryParse(key.toString());
            if (id == null || id == 0 || value is! Map) return;
            final progress = WatchProgress.fromJson(
              value.map((k, v) => MapEntry(k.toString(), v)),
            );
            if (progress == null) return;
            final canonical = _canonicalProgressId(id);
            final existing = _progress[canonical];
            if (existing == null ||
                progress.updatedAt.isAfter(existing.updatedAt)) {
              _progress[canonical] = progress;
            }
            if (canonical != id) migratedProgress = true;
          });
        }
      } catch (_) {
        // см. выше.
      }
    }
    if (migratedProgress) _persistProgress();
  }

  /// All entries, newest first; the snapshot is reused until entries change.
  List<LibraryEntry> get all => _collectionView.all;

  /// Serializes collection lists and progress in the portable backup format.
  Map<String, Object?> toBackupJson() => {
    'watching': byStatus(CollectionStatus.watching)
        .map((entry) => entry.toJson())
        .toList(),
    'completed': byStatus(CollectionStatus.completed)
        .map((entry) => entry.toJson())
        .toList(),
    'planned': byStatus(CollectionStatus.planned)
        .map((entry) => entry.toJson())
        .toList(),
    'favorites': favorites().map((entry) => entry.toJson()).toList(),
    'progress': _progress.map(
      (id, value) => MapEntry(id.toString(), value.toJson()),
    ),
  };

  /// Applies an already validated backup, replacing or merging local records.
  /// A merge keeps newer metadata and progress and combines favorite flags.
  /// Storage failures are surfaced without changing the in-memory library.
  Future<void> importBackup(
    LibraryImportSnapshot snapshot, {
    required bool replace,
  }) async {
    if (_importing) throw StateError('Импорт библиотеки уже выполняется.');
    _importing = true;
    try {
      final entries = replace
          ? <int, LibraryEntry>{
              for (final entry in snapshot.entries.entries)
                entry.key: entry.value.copyWith(
                  anime: entry.value.anime.immutableSnapshot(),
                ),
            }
          : Map<int, LibraryEntry>.of(_entries);
      final progress = replace
          ? Map<int, WatchProgress>.of(snapshot.progress)
          : Map<int, WatchProgress>.of(_progress);

      if (!replace) {
        for (final incoming in snapshot.entries.entries) {
          final existing = entries[incoming.key];
          if (existing == null) {
            entries[incoming.key] = incoming.value.copyWith(
              anime: incoming.value.anime.immutableSnapshot(),
            );
            continue;
          }
          final importedIsNewer = incoming.value.updatedAt.isAfter(
            existing.updatedAt,
          );
          final newest = importedIsNewer
              ? incoming.value.copyWith(
                  anime: incoming.value.anime.immutableSnapshot(),
                )
              : existing;
          entries[incoming.key] = LibraryEntry(
            anime: newest.anime,
            status: importedIsNewer
                ? incoming.value.status ?? existing.status
                : existing.status ?? incoming.value.status,
            favorite: existing.favorite || incoming.value.favorite,
            updatedAt: newest.updatedAt,
          );
        }
        for (final incoming in snapshot.progress.entries) {
          final existing = progress[incoming.key];
          if (existing == null ||
              incoming.value.updatedAt.isAfter(existing.updatedAt)) {
            progress[incoming.key] = incoming.value;
          }
        }
      }

      final libraryJson = jsonEncode(
        entries.values.map((entry) => entry.toJson()).toList(),
      );
      final progressJson = jsonEncode(
        progress.map((id, value) => MapEntry(id.toString(), value.toJson())),
      );
      final previousLibrary = _prefs.getString(_libraryKey);
      final previousProgress = _prefs.getString(_progressKey);
      try {
        await _writeImportValue(_libraryKey, libraryJson);
        await _writeImportValue(_progressKey, progressJson);
      } catch (error, stackTrace) {
        Object? rollbackError;
        for (final entry in {
          _libraryKey: previousLibrary,
          _progressKey: previousProgress,
        }.entries) {
          try {
            await _restoreImportValue(entry.key, entry.value);
          } catch (error) {
            rollbackError ??= error;
          }
        }
        if (rollbackError != null) {
          throw StateError(
            'Не удалось откатить импорт библиотеки после ошибки $error: $rollbackError',
          );
        }
        Error.throwWithStackTrace(error, stackTrace);
      }

      _entries
        ..clear()
        ..addAll(entries);
      _progress
        ..clear()
        ..addAll(progress);
      _collections = null;
    } finally {
      _importing = false;
    }
    notifyListeners();
  }

  Future<void> _writeImportValue(String key, String value) async {
    if (!await _prefs.setString(key, value)) {
      throw StateError('Не удалось сохранить данные библиотеки «$key».');
    }
  }

  Future<void> _restoreImportValue(String key, String? value) async {
    final restored = value == null
        ? await _prefs.remove(key)
        : await _prefs.setString(key, value);
    if (!restored) {
      throw StateError('Не удалось восстановить данные библиотеки «$key».');
    }
  }

  /// Favorite entries, newest first, as a shared immutable snapshot.
  List<LibraryEntry> favorites() => _collectionView.favorites;

  /// Entries in [status], newest first, as a shared immutable snapshot.
  List<LibraryEntry> byStatus(CollectionStatus status) =>
      _collectionView.byStatus[status]!;

  /// Number of favorites in the current collection snapshot.
  int countFavorites() => favorites().length;

  /// Number of entries in [status] in the current collection snapshot.
  int countStatus(CollectionStatus status) => byStatus(status).length;

  /// Looks up an entry using its canonical library ID.
  LibraryEntry? entryFor(int id) => _entries[id];

  /// Returns an entry's collection status, or null when it has none.
  CollectionStatus? statusOf(int id) => _entries[id]?.status;

  /// Whether the canonical library entry is marked as a favorite.
  bool isFavorite(int id) => _entries[id]?.favorite ?? false;

  /// Reads progress, accepting both canonical IDs and older negative IDs.
  WatchProgress? progressFor(int id) => _progress[_canonicalProgressId(id)];

  /// Last selected episode, or null if no progress has been saved.
  int? lastEpisodeFor(int id) => _progress[_canonicalProgressId(id)]?.episode;

  /// Last selected translation ID, or [fallback] for an unwatched entry.
  String voiceFor(int id, {String fallback = 'anilibria'}) =>
      _progress[_canonicalProgressId(id)]?.voice ?? fallback;

  /// Updates stored metadata without changing membership, flags, or recency.
  /// Releases absent from the library are ignored.
  void syncSnapshot(AnimeRelease anime) {
    if (_importing) return;
    final snapshot = anime.immutableSnapshot();
    final key = snapshot.libraryId;
    final current = _entries[key];
    if (current == null) return;
    _entries[key] = current.copyWith(anime: snapshot);
    _persistLibrary();
    notifyListeners();
  }

  /// Moves an anime into [status], refreshing its metadata and recency.
  /// Clearing the status removes the entry unless it remains a favorite.
  void setStatus(AnimeRelease anime, CollectionStatus? status) {
    if (_importing) return;
    final snapshot = anime.immutableSnapshot();
    final key = snapshot.libraryId;
    final current = _entries[key];
    if (status == null) {
      if (current == null) return;
      if (!current.favorite) {
        _entries.remove(key);
      } else {
        _entries[key] = current.copyWith(
          anime: snapshot,
          clearStatus: true,
          updatedAt: DateTime.now(),
        );
      }
    } else {
      _entries[key] =
          (current ??
                  LibraryEntry(
                    anime: snapshot,
                    status: null,
                    favorite: false,
                    updatedAt: DateTime.now(),
                  ))
              .copyWith(
                anime: snapshot,
                status: status,
                updatedAt: DateTime.now(),
              );
    }
    _persistLibrary();
    notifyListeners();
  }

  /// Toggles favorite membership and removes entries with no remaining status.
  void toggleFavorite(AnimeRelease anime) {
    if (_importing) return;
    final snapshot = anime.immutableSnapshot();
    final key = snapshot.libraryId;
    final current = _entries[key];
    if (current == null) {
      _entries[key] = LibraryEntry(
        anime: snapshot,
        status: null,
        favorite: true,
        updatedAt: DateTime.now(),
      );
    } else if (current.favorite) {
      if (current.status == null) {
        _entries.remove(key);
      } else {
        _entries[key] = current.copyWith(
          anime: snapshot,
          favorite: false,
          updatedAt: DateTime.now(),
        );
      }
    } else {
      _entries[key] = current.copyWith(
        anime: snapshot,
        favorite: true,
        updatedAt: DateTime.now(),
      );
    }
    _persistLibrary();
    notifyListeners();
  }

  /// Migrate a legacy temporary Shikimori-only entry (negative id) to the
  /// real playable release. New entries are already stored under the canonical
  /// id, so this is a no-op for them.
  void adoptEntry(int temporaryId, AnimeRelease release) {
    if (_importing) return;
    final temporary = _entries.remove(temporaryId);
    if (temporary == null) return;
    final snapshot = release.immutableSnapshot();
    final key = snapshot.libraryId;
    final current = _entries[key];
    final favorite = temporary.favorite || (current?.favorite ?? false);
    final status = current?.status ?? temporary.status;
    if (status != null || favorite) {
      _entries[key] = LibraryEntry(
        anime: snapshot,
        status: status,
        favorite: favorite,
        updatedAt: DateTime.now(),
      );
    }
    _persistLibrary();
    notifyListeners();
  }

  /// Saves valid playback progress under the canonical library ID.
  ///
  /// An omitted position preserves existing progress for the same episode and
  /// translation; changing either starts at zero. Identical updates are ignored.
  void saveProgress({
    required int releaseId,
    required int episode,
    required String voice,
    double? positionSeconds,
  }) {
    if (_importing) return;
    if (releaseId == 0 || episode < 1) return;
    final key = _canonicalProgressId(releaseId);
    final current = _progress[key];
    final samePlayback =
        current != null && current.episode == episode && current.voice == voice;
    if (positionSeconds == null && samePlayback) return;
    final nextPosition = positionSeconds ?? 0;
    if (!nextPosition.isFinite ||
        nextPosition < 0 ||
        nextPosition > const Duration(days: 7).inSeconds) {
      return;
    }
    if (current != null &&
        samePlayback &&
        current.positionSeconds == nextPosition) {
      return;
    }
    _progress[key] = WatchProgress(
      episode: episode,
      voice: voice,
      updatedAt: DateTime.now(),
      positionSeconds: nextPosition,
    );
    _persistProgress();
    notifyListeners();
  }

  /// Progress uses the same canonical id as library entries. Temporary
  /// Shikimori snapshots have a negative release id (`-shikimoriId`).
  static int _canonicalProgressId(int releaseId) =>
      releaseId < 0 ? -releaseId : releaseId;

  /// Invalidates derived collections and schedules persistence of entry changes.
  void _persistLibrary() {
    _collections = null;
    final data = _entries.values.map((entry) => entry.toJson()).toList();
    unawaited(_prefs.setString(_libraryKey, jsonEncode(data)));
  }

  /// Schedules progress persistence without rebuilding collection snapshots.
  void _persistProgress() {
    final data = _progress.map(
      (id, progress) => MapEntry(id.toString(), progress.toJson()),
    );
    unawaited(_prefs.setString(_progressKey, jsonEncode(data)));
  }
}

/// Derived collection views, built together so all tabs share one sorted pass.
class _LibraryCollections {
  factory _LibraryCollections(Iterable<LibraryEntry> entries) {
    final all = entries.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final favorites = <LibraryEntry>[];
    final byStatus = {
      for (final status in CollectionStatus.values) status: <LibraryEntry>[],
    };
    for (final entry in all) {
      if (entry.favorite) favorites.add(entry);
      if (entry.status case final status?) byStatus[status]!.add(entry);
    }
    return _LibraryCollections._(
      all: List.unmodifiable(all),
      favorites: List.unmodifiable(favorites),
      byStatus: Map.unmodifiable(
        byStatus.map(
          (status, entries) =>
              MapEntry(status, List<LibraryEntry>.unmodifiable(entries)),
        ),
      ),
    );
  }

  const _LibraryCollections._({
    required this.all,
    required this.favorites,
    required this.byStatus,
  });

  final List<LibraryEntry> all;
  final List<LibraryEntry> favorites;
  final Map<CollectionStatus, List<LibraryEntry>> byStatus;
}
