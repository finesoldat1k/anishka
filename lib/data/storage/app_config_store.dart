import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/storage/app_data_files.dart';
import 'package:anishka/data/storage/config_schema.dart';
import 'package:flutter/foundation.dart';

/// Owns validated settings and serializes atomic writes to `config.json`.
///
/// Collection values are immutable snapshots. Synchronous changes share one
/// write, and changes made during a write are combined into the next snapshot.
/// Import blocks setters until the candidate is committed or rolled back.
class AppConfigStore extends ChangeNotifier {
  AppConfigStore._(this.files);

  final AppDataFiles files;
  late Map<String, dynamic> _settings;
  Future<void> _pending = Future.value();
  bool _dirty = false;
  bool _writing = false;
  Object? _saveError;
  bool _disposed = false;
  bool _importing = false;
  Completer<void>? _importDone;
  int _revision = 0;
  int get revision => _revision;
  final List<String> repairs = [];
  String? recoveryMessage;

  String get configPath => files.pathFor('config.json');
  String get backupPath => files.pathFor('config.json.bak');
  Object? get saveError => _saveError;
  bool get importing => _importing;

  /// Loads and repairs settings, optionally migrating when no config exists.
  /// Persists the normalized snapshot; write failures are exposed by [saveError].
  static Future<AppConfigStore> open({
    required AppDataFiles files,
    required Set<String> themeIds,
    Future<Map<String, dynamic>> Function()? migrate,
  }) async {
    final store = AppConfigStore._(files);
    Object? raw;
    try {
      final text = await files.read('config.json');
      if (text == null) {
        raw = migrate == null ? null : await migrate();
      } else {
        final root = jsonDecode(text);
        if (root is! Map ||
            root['format'] != configFormat ||
            root['version'] != configVersion ||
            root['settings'] is! Map) {
          throw const FormatException('Формат config.json не поддерживается.');
        }
        raw = root['settings'];
      }
    } catch (_) {
      store.recoveryMessage = 'Не удалось прочитать config.json. Восстановлены стандартные настройки.';
    }
    store._settings = _snapshotSettings(
      normalizeConfigSettings(raw, themeIds: themeIds, repairs: store.repairs),
    );
    if (store.recoveryMessage == null &&
        raw != null &&
        store.repairs.isNotEmpty) {
      store.recoveryMessage =
          'Исправлены настройки: ${store.repairs.join(', ')}.';
    }
    await store._save();
    return store;
  }

  /// Reads a setting by its legacy key, or null for an unknown key.
  /// Collections can be shared safely and retain their values after later edits.
  Object? getValue(String key) {
    final field = configFields[key];
    if (field == null) return null;
    return (_settings[field.section] as Map)[field.name];
  }

  /// Validates and updates memory immediately, then waits for the save batch.
  ///
  /// Throws [ArgumentError] for an unknown key or invalid value. Returns false
  /// during import or after a failed save. Equal values reuse the pending save;
  /// after a failure, setting the same value retries persistence.
  Future<bool> setValue(String key, Object? value) {
    // Player callbacks may fire while a modal import is in progress. The final
    // revision notification reloads their stores from the committed config.
    if (_importing) return Future.value(false);
    final field = configFields[key];
    if (field == null || !field.isValid(value)) {
      throw ArgumentError.value(
        value,
        key,
        'Неизвестная настройка или значение.',
      );
    }
    final section = _settings[field.section] as Map;
    final current = section[field.name];
    final unchanged = switch ((current, value)) {
      (List previous, List next) => listEquals(previous, next),
      (Map previous, Map next) => mapEquals(previous, next),
      _ => current == value,
    };
    if (unchanged && _saveError == null) {
      return _pending.then((_) => _saveError == null);
    }
    section[field.name] = _snapshotValue(value);
    return _save().then((_) => _saveError == null);
  }

  /// Restores a known setting's schema default through the normal save queue.
  Future<bool> resetValue(String key) =>
      setValue(key, configFields[key]!.defaultValue);

  String _encode() => const JsonEncoder.withIndent('  ').convert({
    'format': configFormat,
    'version': configVersion,
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
    'settings': _settings,
  });

  /// Schedules the latest state, encoding only when a disk write can begin.
  /// A failed write is reported without discarding newer queued changes.
  Future<void> _save() {
    _dirty = true;
    if (_writing) return _pending;
    _writing = true;
    _pending = Future<void>(() async {
      while (_dirty) {
        _dirty = false;
        try {
          await files.writeAtomic('config.json', _encode());
          _saveError = null;
        } catch (error) {
          _saveError = error;
        }
      }
      _writing = false;
      if (!_disposed) notifyListeners();
    });
    return _pending;
  }

  /// Waits until writes and any active import settle, then reports save errors.
  /// Includes writes queued by listeners while a previous write completes.
  Future<void> flush() async {
    while (true) {
      final pending = _pending;
      await pending;
      await _importDone?.future;
      if (identical(pending, _pending) && !_importing) break;
    }
    if (_saveError case final error?) throw error;
  }

  /// Retries persisting the current snapshot after a save failure. Waits for an
  /// active import and throws if the new write also fails.
  Future<void> retrySave() async {
    await _importDone?.future;
    if (_disposed) throw StateError('Хранилище настроек закрыто.');
    await _save();
    await flush();
  }

  /// Copies parsed or migrated collections before the store takes ownership.
  static Map<String, dynamic> _snapshotSettings(
    Map<String, dynamic> settings,
  ) => settings.map(
    (section, values) => MapEntry(
      section,
      (values as Map<String, dynamic>).map(
        (key, value) => MapEntry(key, _snapshotValue(value)),
      ),
    ),
  );

  /// Schema collections contain only scalar values, so one immutable copy suffices.
  static Object? _snapshotValue(Object? value) => switch (value) {
    List items => List.unmodifiable(items),
    Map entries => Map.unmodifiable(entries),
    _ => value,
  };

  /// Export reads the actual file, preserving its contents and timestamp.
  Future<String> exportJson() async {
    await flush();
    final text = await files.read('config.json');
    if (text == null) throw StateError('Файл config.json не найден.');
    return text;
  }

  /// Copies the settled config bytes into the backup file before replacement.
  Future<void> backupCurrent() async {
    await files.writeAtomic('config.json.bak', await exportJson());
  }

  /// Back up first, then load the candidate. Failed loading restores exact bytes.
  /// Theme availability is snapshotted before waiting for pending writes.
  Future<void> importJson(
    String source, {
    required Set<String> themeIds,
  }) async {
    if (_importing) throw StateError('Импорт уже выполняется.');
    final availableThemeIds = Set<String>.unmodifiable(themeIds);
    _importing = true;
    final done = _importDone = Completer<void>();
    final previousSettings = _settings;
    String? previous;
    var backedUp = false;
    try {
      await _pending;
      if (_saveError case final error?) throw error;
      previous = await files.read('config.json');
      if (previous == null) throw StateError('Текущий config.json не найден.');
      await files.writeAtomic('config.json.bak', previous);
      backedUp = true;
      if (utf8.encode(source).length > 8 * 1024 * 1024) {
        throw const FormatException('Файл конфигурации превышает 8 МБ.');
      }
      await files.writeAtomic('config.json', source);
      final candidate = await files.read('config.json');
      final root = jsonDecode(candidate!);
      if (root is! Map ||
          root['format'] != configFormat ||
          root['version'] != configVersion ||
          root['updatedAt'] is! String ||
          DateTime.tryParse(root['updatedAt'] as String) == null) {
        throw const FormatException(
          'Формат или версия конфигурации не поддерживается.',
        );
      }
      _settings = _snapshotSettings(
        normalizeConfigSettings(
          root['settings'],
          strict: true,
          themeIds: availableThemeIds,
        ),
      );
      _saveError = null;
      recoveryMessage = null;
    } catch (error) {
      _settings = previousSettings;
      if (backedUp) {
        try {
          await files.writeAtomic('config.json', previous!);
        } catch (rollbackError) {
          _saveError = rollbackError;
          throw StateError(
            'Не удалось восстановить config.json. Прежний файл сохранён в $backupPath. Ошибка: $rollbackError',
          );
        }
      }
      rethrow;
    } finally {
      _importing = false;
      _revision++;
      _importDone = null;
      done.complete();
      // Listeners may start another import; release this import's state first.
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
