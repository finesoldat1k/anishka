import 'dart:convert';

import 'package:anishka/data/storage/app_data_files.dart';

typedef LibraryPaths = ({String directory, String anime, bool isVirtual});

/// JSON files belonging to the local library. A playback checkpoint only
/// dirties its own file, even when there are many items in the collections.
class LibraryFiles {
  LibraryFiles(this._files);

  final AppDataFiles _files;
  LibraryPaths get paths => (
    directory: _files.pathFor('library'),
    anime: _files.pathFor('library/anime'),
    isVirtual: _files.isVirtual,
  );

  static const categories = ['favorites', 'watching', 'completed', 'planned'];
  static String listPath(String category) => 'library/$category.json';
  static String animePath(int id) => 'library/anime/$id.json';

  Object? loadError;
  Object? _saveError;
  Object? get error => _saveError ?? loadError;
  void Function()? onErrorChanged;

  /// A missing list is initialized on startup. A malformed file is left in
  /// place and does not prevent other collections or titles from loading.
  Future<Map<String, Set<int>>> readLists() async {
    final lists = <String, Set<int>>{};
    for (final category in categories) {
      final path = listPath(category);
      try {
        final text = await _files.read(path);
        if (text == null) continue;
        final ids = jsonDecode(text);
        if (ids is! List) throw FormatException('Неверный список «$path».');
        lists[category] = ids.whereType<int>().where((id) => id > 0).toSet();
      } catch (error) {
        loadError ??= error;
        lists[category] = {};
      }
    }
    return lists;
  }

  /// Unlisted titles may still have progress. Limit concurrent reads and
  /// release each batch of decoded snapshots before reading the next one.
  Future<void> readAnime(
    void Function(int id, Map<String, dynamic> data) onRecord,
  ) async {
    final List<String> names;
    try {
      names = await _files.listLibraryAnime();
    } catch (error) {
      loadError ??= error;
      return;
    }
    final pattern = RegExp(r'^([1-9][0-9]*)\.json$');
    Future<void> read(String name) async {
      final match = pattern.firstMatch(name);
      if (match == null) return;
      final id = int.tryParse(match[1]!);
      if (id == null || '$id.json' != name) return;
      Map<String, dynamic> record = const {};
      try {
        final text = await _files.read(animePath(id));
        if (text == null) return;
        final data = jsonDecode(text);
        if (data is! Map<String, dynamic> || data['shikimori_id'] != id) {
          throw FormatException('Неверная запись «${animePath(id)}».');
        }
        record = data;
      } catch (error) {
        loadError ??= error;
      }
      // Keep the ID known so a visit or missing-card repair cannot replace
      // an unreadable file with a blank checkpoint.
      onRecord(id, record);
    }

    const batchSize = 16;
    for (var i = 0; i < names.length; i += batchSize) {
      await Future.wait(names.skip(i).take(batchSize).map(read));
    }
  }

  final _dirty = <String, String>{};
  Future<void> _pending = Future.value();
  bool _scheduled = false;

  /// Coalesce rapid changes and serialize atomic writes. Retain failed and
  /// superseded writes so the next batch can save the latest state.
  void schedule(Map<String, String> changes) {
    _dirty.addAll(changes);
    if (_scheduled || _dirty.isEmpty) return;
    _scheduled = true;
    _pending = _pending.then((_) async {
      _scheduled = false;
      final previousError = _saveError;
      _saveError = null;
      for (final item in _dirty.entries.toList()) {
        try {
          await _files.writeAtomic(item.key, item.value);
          if (_dirty[item.key] == item.value) _dirty.remove(item.key);
        } catch (error) {
          _saveError ??= error;
        }
      }
      if (previousError != _saveError) onErrorChanged?.call();
    });
  }

  Future<void> flush() async {
    if (_saveError != null) schedule(const {});
    while (true) {
      final pending = _pending;
      await pending;
      if (identical(pending, _pending)) break;
    }
    if (_saveError case final error?) throw error;
  }

  /// Imports must either publish the entire candidate or restore the exact
  /// previous contents, including the absence of newly created records.
  Future<void> importFiles(Map<String, String> changes) async {
    await flush();
    final previous = <String, String?>{};
    try {
      for (final item in changes.entries) {
        final old = await _files.read(item.key);
        if (old == item.value) continue;
        previous[item.key] = old;
        await _files.writeAtomic(item.key, item.value);
      }
    } catch (error) {
      Object? rollbackError;
      for (final path in previous.keys.toList().reversed) {
        try {
          final old = previous[path];
          if (old == null) {
            await _files.delete(path);
          } else {
            await _files.writeAtomic(path, old);
          }
        } catch (failure) {
          rollbackError ??= failure;
        }
      }
      if (rollbackError != null) {
        throw StateError(
          'Не удалось откатить импорт библиотеки после ошибки $error: $rollbackError',
        );
      }
      rethrow;
    }
  }
}
