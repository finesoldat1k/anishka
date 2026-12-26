import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:anishka/data/storage/library_files.dart';
import 'package:anishka/data/storage/search_store.dart';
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
    this.episodeCompleted = false,
    this.watchedEpisodes = const {},
  });

  final int episode;
  final String voice;
  final DateTime updatedAt;
  final double positionSeconds;

  /// A replay can be at 0:00 and still have a checkmark from an earlier visit.
  final bool episodeCompleted;

  /// Ordinals belong to the anime, never to a particular voice or provider.
  final Set<int> watchedEpisodes;

  /// Prefer an unfinished episode. After the end, reveal the next available
  /// unwatched one without inferring that skipped episodes were watched.
  int? continuationIn(List<AnimeEpisode> episodes) {
    int? next;
    for (final item in episodes) {
      if (!item.hasStream) continue;
      if (!episodeCompleted && item.ordinal == episode) return episode;
      if (episodeCompleted &&
          item.ordinal > episode &&
          !watchedEpisodes.contains(item.ordinal) &&
          (next == null || item.ordinal < next)) {
        next = item.ordinal;
      }
    }
    return next;
  }

  WatchProgress merge(WatchProgress other) {
    final latest = other.updatedAt.isAfter(updatedAt) ? other : this;
    return WatchProgress(
      episode: latest.episode,
      voice: latest.voice,
      updatedAt: latest.updatedAt,
      positionSeconds: latest.positionSeconds,
      episodeCompleted: latest.episodeCompleted,
      watchedEpisodes: Set.unmodifiable({
        ...watchedEpisodes,
        ...other.watchedEpisodes,
      }),
    );
  }

  Map<String, dynamic> toJson() => {
    'episode': episode,
    'voice': voice,
    'updated_at': updatedAt.toIso8601String(),
    'position_seconds': positionSeconds,
    'episode_completed': episodeCompleted,
    if (watchedEpisodes.isNotEmpty)
      'watched_episodes': watchedEpisodes.toList()..sort(),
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
    final watched = json['watched_episodes'] ?? const [];
    if (watched is! List || watched.any((n) => n is! int || n < 1)) return null;
    // Older files used a watched ordinal at zero seconds to mean the end.
    final wasAtEnd = (rawPosition ?? 0) == 0 && watched.contains(episode);
    final completed = json['episode_completed'] ?? wasAtEnd;
    if (completed is! bool || (completed && !wasAtEnd)) return null;
    return WatchProgress(
      episode: episode,
      voice: asString(json['voice']) ?? 'anilibria',
      updatedAt: asDate(json['updated_at']) ?? DateTime.now(),
      positionSeconds: (rawPosition as num?)?.toDouble() ?? 0,
      episodeCompleted: completed,
      watchedEpisodes: Set<int>.unmodifiable(watched.cast<int>()),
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
  /// In-memory snapshot seeded with any pre-migration records. The app uses
  /// [open] to attach its data directory before exposing the store to the UI.
  LibraryStore(SharedPreferences preferences) {
    if (preferences.get(_migratedKey) != true) _loadLegacy(preferences);
  }

  static const _libraryKey = 'anishka.library.v1';
  static const _progressKey = 'anishka.progress.v1';
  static const _migratedKey = 'anishka.library.migrated.v2';

  LibraryFiles? _files;
  Map<String, String> _listJson = const {};
  final _knownIds = <int>{};
  final _invalidLegacy = <String>{};
  final Map<int, LibraryEntry> _entries = {};
  final Map<int, WatchProgress> _progress = {};
  _LibraryCollections? _collections;
  Completer<void>? _importDone;
  bool get _importing => _importDone != null;
  Object? get storageError => _files?.error;
  LibraryPaths? get paths => _files?.paths;

  /// Includes visits without a bookmark or playback checkpoint. The in-memory
  /// constructor can also have legacy entries that haven't been migrated yet.
  int get recordCount => _files == null
      ? {..._knownIds, ..._entries.keys, ..._progress.keys}.length
      : _knownIds.length;
  int get progressCount => _progress.length;
  int get watchedEpisodeCount => _progress.values.fold<int>(
    0,
    (total, item) => total + item.watchedEpisodes.length,
  );

  _LibraryCollections get _collectionView =>
      _collections ??= _LibraryCollections(_entries.values);

  static Future<LibraryStore> open(
    SharedPreferences preferences, {
    required AppDataFiles files,
  }) async {
    final store = LibraryStore(preferences);
    final disk = store._files = LibraryFiles(files);
    await store._restore(disk, preferences);
    disk.onErrorChanged = store.notifyListeners;
    return store;
  }

  @override
  void dispose() {
    _files?.onErrorChanged = null;
    super.dispose();
  }

  Future<void> _restore(
    LibraryFiles disk,
    SharedPreferences preferences,
  ) async {
    final migrating = preferences.get(_migratedKey) != true;
    final legacyIds = {..._entries.keys, ..._progress.keys};
    final lists = await disk.readLists();
    final favorites = lists['favorites'] ?? const <int>{};
    final statuses = <int, CollectionStatus>{
      for (final status in CollectionStatus.values)
        for (final id in lists[status.name] ?? const <int>{}) id: status,
    };

    // Membership comes exclusively from the four ID lists. The title file
    // stores only playback and the snapshot needed to display a saved card.
    void restoreEntry(int id, Map<String, dynamic> data) {
      final legacy = _entries[id];
      final favorite = favorites.contains(id) || (legacy?.favorite ?? false);
      final status = statuses[id] ?? legacy?.status;
      if (!favorite && status == null) return;
      final snapshot = AnimeRelease.fromSnapshot(asMap(data['anime']));
      final anime = snapshot.libraryId == id && snapshot.id != 0
          ? snapshot.immutableSnapshot()
          : legacy?.anime ??
                AnimeRelease.fromSnapshot({
                  'id': -id,
                  'shikimori_id': id,
                  'name': 'аниме #$id',
                }).immutableSnapshot();
      _entries[id] = LibraryEntry(
        anime: anime,
        status: status,
        favorite: favorite,
        updatedAt:
            asDate(data['collection_updated_at']) ??
            legacy?.updatedAt ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
    }

    await disk.readAnime((id, data) {
      _knownIds.add(id);
      restoreEntry(id, data);
      if (data['episode'] == null) return;
      final progress = WatchProgress.fromJson(data);
      if (progress != null) {
        _progress[id] = _progress[id]?.merge(progress) ?? progress;
      } else {
        disk.loadError ??= FormatException(
          'Неверный прогресс в «${LibraryFiles.animePath(id)}».',
        );
      }
    });
    for (final id in {...favorites, ...statuses.keys}.difference(_knownIds)) {
      restoreEntry(id, const {});
    }

    final missing = {..._entries.keys, ..._progress.keys}.difference(_knownIds);
    if (migrating) {
      final history = SearchStore(preferences);
      for (final visit in history.visited) {
        if (visit.isShikimori && !_knownIds.contains(visit.id)) {
          missing.add(visit.id);
        }
      }
      history.dispose();
    }
    _knownIds.addAll(missing);
    _listJson = _encodeLists(_collectionView);
    final missingLists = Map.of(_listJson);
    if (legacyIds.isEmpty) {
      for (final category in lists.keys) {
        missingLists.remove(LibraryFiles.listPath(category));
      }
    }
    disk.schedule({
      for (final id in {...missing, ...legacyIds})
        LibraryFiles.animePath(id): _encodeAnime(
          id,
          _entries[id],
          _progress[id],
        ),
      ...missingLists,
    });
    try {
      await disk.flush();
      // A failed or interrupted migration must be safe to repeat. Never
      // discard the original preferences until all files have been written.
      if (migrating &&
          disk.error == null &&
          await preferences.setBool(_migratedKey, true)) {
        for (final key in [_libraryKey, _progressKey]) {
          if (!_invalidLegacy.contains(key) && preferences.containsKey(key)) {
            await preferences.remove(key);
          }
        }
      }
    } catch (error) {
      // Keep the imported data usable in memory even on a read-only volume.
      disk.loadError ??= error;
    }
  }

  /// Restores valid local records and migrates older temporary IDs.
  void _loadLegacy(SharedPreferences preferences) {
    final rawLibrary = preferences.get(_libraryKey);
    if (rawLibrary is String && rawLibrary.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLibrary);
        if (decoded is! List) throw const FormatException();
        for (final item in decoded) {
          var entry = LibraryEntry.fromJson(asMap(item));
          if (entry != null) {
            // Older versions stored temporary snapshots under a negative id.
            // Re-home them under the canonical Shikimori id so favourite and
            // status lookups never depend on whether sources have loaded.
            final key = entry.anime.libraryId.abs();
            if (entry.anime.libraryId < 0) {
              entry = entry.copyWith(
                anime: entry.anime.copyWith(shikimoriId: key),
              );
            }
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
          } else {
            _invalidLegacy.add(_libraryKey);
          }
        }
        _entries.removeWhere(
          (_, entry) => entry.status == null && !entry.favorite,
        );
      } catch (_) {
        _invalidLegacy.add(_libraryKey);
      }
    }
    final rawProgress = preferences.get(_progressKey);
    if (rawProgress is String && rawProgress.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawProgress);
        if (decoded is! Map) throw const FormatException();
        // Older players sometimes saved the provider release ID. Only
        // translate it if a single saved card supplies an unambiguous match.
        final releases = <int, int?>{};
        for (final item in _entries.entries) {
          final release = item.value.anime.id;
          if (release <= 0 || _entries.containsKey(release)) continue;
          releases[release] = releases.containsKey(release) ? null : item.key;
        }
        for (final item in decoded.entries) {
          final id = int.tryParse(item.key.toString());
          final progress = WatchProgress.fromJson(asMap(item.value));
          if (id == null || id == 0 || progress == null) {
            _invalidLegacy.add(_progressKey);
            continue;
          }
          final canonical = releases[id] ?? _canonicalProgressId(id);
          final existing = _progress[canonical];
          _progress[canonical] = existing?.merge(progress) ?? progress;
        }
      } catch (_) {
        _invalidLegacy.add(_progressKey);
      }
    }
  }

  /// Opening the details page is not a playback event or a collection edit.
  void recordOpened(int shikimoriId) {
    if (_importing || shikimoriId <= 0 || _knownIds.contains(shikimoriId)) {
      return;
    }
    _persistAnime(shikimoriId);
  }

  Future<void> flush() async {
    await _importDone?.future;
    await _files?.flush();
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
    final done = _importDone = Completer<void>();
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
          progress[incoming.key] =
              existing?.merge(incoming.value) ?? incoming.value;
        }
      }

      // Replacement clears omitted checkpoints but keeps the fact that a
      // title was opened. Visit-only records are not part of a backup.
      final changed = {
        ...snapshot.entries.keys,
        ...snapshot.progress.keys,
        if (replace) ..._entries.keys,
        if (replace) ..._progress.keys,
      };
      final collections = _LibraryCollections(entries.values);
      final indexes = _encodeLists(collections);
      await _files?.importFiles({
        for (final id in changed)
          LibraryFiles.animePath(id): _encodeAnime(
            id,
            entries[id],
            progress[id],
          ),
        ...indexes,
      });

      _knownIds.addAll(changed);
      _listJson = indexes;
      _entries
        ..clear()
        ..addAll(entries);
      _progress
        ..clear()
        ..addAll(progress);
      _collections = collections;
    } finally {
      _importDone = null;
      done.complete();
    }
    notifyListeners();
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
    _collections = null;
    _persistAnime(key);
    notifyListeners();
  }

  /// Moves an anime into [status], refreshing its metadata and recency.
  /// Clearing the status removes the entry unless it remains a favorite.
  void setStatus(AnimeRelease anime, CollectionStatus? status) {
    if (_importing || anime.libraryId <= 0) return;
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
    _persistLibrary(key);
    notifyListeners();
  }

  /// Toggles favorite membership and removes entries with no remaining status.
  void toggleFavorite(AnimeRelease anime) {
    if (_importing || anime.libraryId <= 0) return;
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
    _persistLibrary(key);
    notifyListeners();
  }

  /// Saves valid playback progress under the canonical library ID.
  ///
  /// Moving the resume point to another ordinal marks only the previous one,
  /// even across restarts. Changing the translation alone is not a view.
  void saveProgress({
    required int releaseId,
    required int episode,
    required String voice,
    double? positionSeconds,
    bool watched = false,
  }) {
    if (_importing) return;
    if (releaseId == 0 || episode < 1) return;
    final key = _canonicalProgressId(releaseId);
    final current = _progress[key];
    final samePlayback =
        current != null && current.episode == episode && current.voice == voice;
    final history = current?.watchedEpisodes ?? const <int>{};
    final previous = current?.episode;
    final markPrevious =
        previous != null && previous != episode && !history.contains(previous);
    final newlyWatched = watched && !history.contains(episode);
    final nextPosition =
        positionSeconds ?? (samePlayback ? current.positionSeconds : 0.0);
    if (!nextPosition.isFinite ||
        nextPosition < 0 ||
        nextPosition > const Duration(days: 7).inSeconds) {
      return;
    }
    final completed = watched && nextPosition == 0;
    if (!newlyWatched &&
        samePlayback &&
        current.episodeCompleted == completed &&
        current.positionSeconds == nextPosition) {
      return;
    }
    _progress[key] = WatchProgress(
      episode: episode,
      voice: voice,
      updatedAt: DateTime.now(),
      positionSeconds: nextPosition,
      episodeCompleted: completed,
      watchedEpisodes: markPrevious || newlyWatched
          ? Set.unmodifiable({
              ...history,
              if (markPrevious) previous,
              if (newlyWatched) episode,
            })
          : history,
    );
    _persistAnime(key);
    notifyListeners();
  }

  /// Progress uses the same canonical id as library entries. Temporary
  /// Shikimori snapshots have a negative release id (`-shikimoriId`).
  static int _canonicalProgressId(int releaseId) =>
      releaseId < 0 ? -releaseId : releaseId;

  static String _encodeAnime(
    int id,
    LibraryEntry? entry,
    WatchProgress? progress,
  ) => const JsonEncoder.withIndent('  ').convert({
    'shikimori_id': id,
    'watched_episodes': const <int>[],
    'episode': null,
    'position_seconds': 0,
    'voice': null,
    ...?progress?.toJson(),
    if (entry != null) ...{
      'collection_updated_at': entry.updatedAt.toIso8601String(),
      'anime': entry.anime.toSnapshotJson(),
    },
  });

  static Map<String, String> _encodeLists(_LibraryCollections collections) {
    String ids(List<LibraryEntry> list) =>
        jsonEncode([for (final item in list) item.anime.libraryId]);
    return {
      LibraryFiles.listPath('favorites'): ids(collections.favorites),
      for (final item in collections.byStatus.entries)
        LibraryFiles.listPath(item.key.name): ids(item.value),
    };
  }

  void _persistAnime(int id) {
    _knownIds.add(id);
    _files?.schedule({
      LibraryFiles.animePath(id): _encodeAnime(id, _entries[id], _progress[id]),
    });
  }

  void _persistLibrary(int id) {
    _collections = null;
    _persistAnime(id);
    if (_files == null) return;
    final lists = _encodeLists(_collectionView);
    _files!.schedule({
      for (final item in lists.entries)
        if (_listJson[item.key] != item.value) item.key: item.value,
    });
    _listJson = lists;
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
