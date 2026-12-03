import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/storage/app_data_files.dart';
import 'package:anishka/data/storage/config_schema.dart';
import 'package:flutter/foundation.dart';

class AppConfigStore extends ChangeNotifier {
  AppConfigStore._(this.files);

  final AppDataFiles files;
  late Map<String, dynamic> _settings;
  Future<void> _pending = Future.value();
  String? _desiredText;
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
    store._settings = normalizeConfigSettings(
      raw,
      themeIds: themeIds,
      repairs: store.repairs,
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

  Object? getValue(String key) {
    final field = configFields[key];
    if (field == null) return null;
    return (_settings[field.section] as Map)[field.name];
  }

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
    (_settings[field.section] as Map)[field.name] = value;
    return _save().then((_) => _saveError == null);
  }

  Future<bool> resetValue(String key) =>
      setValue(key, configFields[key]!.defaultValue);

  String _encode() => const JsonEncoder.withIndent('  ').convert({
    'format': configFormat,
    'version': configVersion,
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
    'settings': _settings,
  });

  Future<void> _save() {
    _desiredText = _encode();
    if (_writing) return _pending;
    _writing = true;
    _pending = Future<void>(() async {
      while (_desiredText != null) {
        final text = _desiredText!;
        _desiredText = null;
        try {
          await files.writeAtomic('config.json', text);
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

  Future<void> flush() async {
    await _pending;
    await _importDone?.future;
    if (_saveError case final error?) throw error;
  }

  /// Export reads the actual file, preserving its contents and timestamp.
  Future<String> exportJson() async {
    await flush();
    final text = await files.read('config.json');
    if (text == null) throw StateError('Файл config.json не найден.');
    return text;
  }

  Future<void> backupCurrent() async {
    await files.writeAtomic('config.json.bak', await exportJson());
  }

  /// Back up first, then load the candidate. Failed loading restores exact bytes.
  Future<void> importJson(
    String source, {
    required Set<String> themeIds,
  }) async {
    if (_importing) throw StateError('Импорт уже выполняется.');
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
      _settings = normalizeConfigSettings(
        root['settings'],
        strict: true,
        themeIds: themeIds,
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
      if (!_disposed) notifyListeners();
      done.complete();
      _importDone = null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
