import 'dart:convert';

import 'package:anishka/config/image_proxy.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/config_schema.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:flutter/foundation.dart';

const _backupFormat = 'anishka-backup';
const _backupVersion = 1;
const _configFormat = 'anishka-config';
const _configVersion = 1;
const maxBackupBytes = 8 * 1024 * 1024;

/// Validated backup data and a preview of what will be imported.
@immutable
class BackupPreview {
  const BackupPreview._({
    required this.exportedAt,
    required this.settings,
    required this.library,
  });

  final DateTime exportedAt;
  final Map<String, dynamic> settings;
  final LibraryImportSnapshot library;

  int get watchingCount => library.watchingCount;
  int get completedCount => library.completedCount;
  int get plannedCount => library.plannedCount;
  int get favoriteCount => library.favoriteCount;
  int get progressCount => library.progress.length;

  static BackupPreview parse(String source) {
    if (utf8.encode(source).length > maxBackupBytes) {
      throw const FormatException('Файл резервной копии превышает 8 МБ.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('Файл содержит некорректный JSON.');
    }
    if (decoded is! Map) {
      throw const FormatException(
        'Файл резервной копии должен быть JSON-объектом.',
      );
    }
    final root = _stringMap(decoded, 'Структура резервной копии повреждена.');
    const rootKeys = {'format', 'version', 'exportedAt', 'settings', 'library'};
    if (root.length != rootKeys.length || !rootKeys.every(root.containsKey)) {
      throw const FormatException(
        'Неизвестный или повреждённый формат резервной копии.',
      );
    }
    if (root['format'] != _backupFormat || root['version'] != _backupVersion) {
      throw const FormatException(
        'Формат или версия резервной копии не поддерживается.',
      );
    }
    final timestamp = root['exportedAt'];
    if (timestamp is! String || DateTime.tryParse(timestamp) == null) {
      throw const FormatException(
        'Дата создания резервной копии имеет неверный формат.',
      );
    }

    final settings = _parseSettings(
      root['settings'],
      errorPrefix: 'резервной копии',
    );

    final rawLibrary = root['library'];
    if (rawLibrary is! Map) {
      throw const FormatException('Библиотека резервной копии повреждена.');
    }
    final library = _stringMap(
      rawLibrary,
      'Библиотека резервной копии повреждена.',
    );
    const libraryKeys = {
      'watching',
      'completed',
      'planned',
      'favorites',
      'progress',
    };
    if (library.length != libraryKeys.length ||
        !libraryKeys.every(library.containsKey)) {
      throw const FormatException(
        'Библиотека не содержит ожидаемые списки и прогресс.',
      );
    }
    final preview = LibraryImportSnapshot.fromJson(
      library: {
        for (final category in const [
          'watching',
          'completed',
          'planned',
          'favorites',
        ])
          category: library[category],
      },
      progress: library['progress'],
    );

    return BackupPreview._(
      exportedAt: DateTime.parse(timestamp),
      settings: _freezeMap(settings),
      library: preview,
    );
  }
}

/// A validated settings profile that can be applied without touching a library.
@immutable
class AppConfigPreview {
  const AppConfigPreview._({
    required this.exportedAt,
    required this.settings,
    required this.source,
    required this.version,
  });

  final DateTime exportedAt;
  final Map<String, dynamic> settings;
  final String source;
  final int version;

  int get customThemeCount {
    final appearance = settings['appearance'] as Map<String, dynamic>;
    return (appearance['customThemes'] as List?)?.length ?? 0;
  }

  static AppConfigPreview parse(String source) {
    if (utf8.encode(source).length > maxBackupBytes) {
      throw const FormatException('Файл конфигурации превышает 8 МБ.');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('Файл содержит некорректный JSON.');
    }
    if (decoded is! Map) {
      throw const FormatException('Конфигурация должна быть JSON-объектом.');
    }
    final root = _stringMap(decoded, 'Структура конфигурации повреждена.');
    if (root['format'] == configFormat && root['version'] == configVersion) {
      final timestamp = root['updatedAt'];
      if (timestamp is! String || DateTime.tryParse(timestamp) == null) {
        throw const FormatException(
          'Дата изменения конфигурации имеет неверный формат.',
        );
      }
      return AppConfigPreview._(
        exportedAt: DateTime.parse(timestamp),
        settings: _freezeMap(
          normalizeConfigSettings(root['settings'], strict: true),
        ),
        source: source,
        version: configVersion,
      );
    }
    const keys = {'format', 'version', 'exportedAt', 'settings'};
    if (root.length != keys.length || !keys.every(root.containsKey)) {
      throw const FormatException(
        'Неизвестный или повреждённый формат конфигурации.',
      );
    }
    if (root['format'] != _configFormat || root['version'] != _configVersion) {
      throw const FormatException(
        'Формат или версия конфигурации не поддерживается.',
      );
    }
    final timestamp = root['exportedAt'];
    if (timestamp is! String || DateTime.tryParse(timestamp) == null) {
      throw const FormatException(
        'Дата создания конфигурации имеет неверный формат.',
      );
    }
    return AppConfigPreview._(
      exportedAt: DateTime.parse(timestamp),
      settings: _freezeMap(
        _parseSettings(root['settings'], errorPrefix: 'конфигурации'),
      ),
      source: source,
      version: _configVersion,
    );
  }
}

/// Creates and applies portable, explicitly versioned local backups.
class AppBackupService {
  const AppBackupService({
    required this.library,
    required this.appearance,
    required this.playback,
    required this.services,
  });

  final LibraryStore library;
  final AppSettingsStore appearance;
  final PlaybackSettingsStore playback;
  final AppServices services;

  String exportJson() => const JsonEncoder.withIndent('  ').convert({
    'format': _backupFormat,
    'version': _backupVersion,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'settings': _settingsJson(),
    'library': library.toBackupJson(),
  });

  Future<String> exportConfigJson() async => appearance.config == null
      ? const JsonEncoder.withIndent('  ').convert({
          'format': _configFormat,
          'version': _configVersion,
          'exportedAt': DateTime.now().toUtc().toIso8601String(),
          'settings': _settingsJson(),
        })
      : await appearance.config!.exportJson();

  Future<void> importJson(
    BackupPreview preview, {
    required bool replaceLibrary,
  }) async {
    final previousSettings = _settingsJson();
    await _restoreSettings(preview.settings);
    try {
      await library.importBackup(preview.library, replace: replaceLibrary);
    } catch (error, stackTrace) {
      try {
        await _restoreSettings(previousSettings);
      } catch (rollbackError) {
        throw StateError(
          'Не удалось восстановить настройки после сбоя импорта библиотеки: $error; ошибка отката: $rollbackError',
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<void> importConfig(AppConfigPreview preview) async {
    final config = appearance.config;
    if (config != null && preview.version == configVersion) {
      await config.importJson(
        preview.source,
        themeIds: appearance.themes.map((theme) => theme.id).toSet(),
      );
      return;
    }
    if (config == null && preview.version == configVersion) {
      await _restoreSettings({
        ...preview.settings,
        'appearance': {
          ...preview.settings['appearance'] as Map<String, dynamic>,
          'customThemes': appearance.toAppearanceJson()['customThemes'],
        },
      });
      return;
    }
    await _restoreSettings(preview.settings);
  }

  Future<AppConfigPreview> previewConfig(String source) async {
    await appearance.config?.backupCurrent();
    return AppConfigPreview.parse(source);
  }

  Map<String, Object?> _settingsJson() => {
    'appearance': appearance.toAppearanceJson(),
    'playback': playback.toBackupJson(),
    'sources': services.toBackupJson(),
    'images': appearance.toImageSettingsJson(),
  };

  Future<void> _restoreSettings(Map<String, dynamic> settings) async {
    final config = appearance.config;
    final themes = appearance.themeRepository;
    if (config != null && themes != null) {
      final importedThemes = AppSettingsStore.themesFromBackup(
        _stringMap(
          settings['appearance'],
          'Настройки внешнего вида повреждены.',
        ),
      );
      final source = const JsonEncoder.withIndent('  ').convert({
        'format': configFormat,
        'version': configVersion,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'settings': normalizeConfigSettings(settings, strict: true),
      });
      await themes.restore(
        importedThemes,
        apply: () => config.importJson(source, themeIds: themes.themeIds),
      );
      return;
    }
    final previous = _settingsJson();
    try {
      await _applySettings(settings);
    } catch (_) {
      // If storage or a provider update fails mid-restore, put the previous
      // configuration back before surfacing the original error.
      try {
        await _applySettings(previous);
      } catch (_) {
        // Preserve the first error; rollback is best effort on storage failure.
      }
      rethrow;
    }
  }

  Future<void> _applySettings(Map<String, dynamic> settings) async {
    await services.restoreBackup(
      _stringMap(settings['sources'], 'Настройки источников повреждены.'),
    );
    await appearance.restoreAppearance(
      _stringMap(settings['appearance'], 'Настройки внешнего вида повреждены.'),
    );
    playback.restoreBackup(
      _stringMap(settings['playback'], 'Настройки плеера повреждены.'),
    );
    appearance.restoreImageSettings(
      _stringMap(settings['images'], 'Настройки изображений повреждены.'),
    );
  }
}

Map<String, dynamic> _parseSettings(
  Object? value, {
  required String errorPrefix,
}) {
  final settings = _stringMap(
    value,
    'В $errorPrefix отсутствуют настройки приложения.',
  );
  const keys = {'appearance', 'playback', 'sources', 'images'};
  if (settings.length != keys.length || !keys.every(settings.containsKey)) {
    throw FormatException('Структура настроек $errorPrefix повреждена.');
  }
  final appearance = _stringMap(
    settings['appearance'],
    'Настройки внешнего вида $errorPrefix повреждены.',
  );
  AppSettingsStore.validateAppearanceBackup(appearance);
  final playback = _stringMap(
    settings['playback'],
    'Настройки плеера $errorPrefix повреждены.',
  )..putIfAbsent('voiceLanguage', () => 'russian');
  _validatePlayback(playback);
  final sources = _stringMap(
    settings['sources'],
    'Настройки источников $errorPrefix повреждены.',
  );
  _validateSources(sources);
  final images = _stringMap(
    settings['images'],
    'Настройки изображений $errorPrefix повреждены.',
  );
  _validateImages(images);
  final normalizedSources = Map<String, dynamic>.of(sources)
    ..putIfAbsent('videoUsage', () => <String, int>{});
  return {
    'appearance': appearance,
    'playback': playback,
    'sources': normalizedSources,
    'images': images,
  };
}

Map<String, dynamic> _freezeMap(Map<String, dynamic> value) =>
    Map<String, dynamic>.unmodifiable({
      for (final entry in value.entries) entry.key: _freezeJson(entry.value),
    });

Object? _freezeJson(Object? value) {
  if (value is Map) {
    final frozen = <String, dynamic>{};
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw const FormatException('В конфигурации найдён неверный ключ.');
      }
      frozen[entry.key as String] = _freezeJson(entry.value);
    }
    return Map<String, dynamic>.unmodifiable(frozen);
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(_freezeJson));
  }
  return value;
}

Map<String, dynamic> _stringMap(Object? value, String error) {
  if (value is! Map) throw FormatException(error);
  try {
    return value.map<String, dynamic>(
      (key, value) => MapEntry(key as String, value),
    );
  } on TypeError {
    throw FormatException(error);
  }
}

void _validatePlayback(Map<String, dynamic> settings) {
  const keys = {
    'decoder',
    'buffer',
    'quality',
    'volume',
    'skipSeconds',
    'autoNextEpisode',
    'episodeActionLeadSeconds',
    'audioLanguage',
    'voiceLanguage',
    'subtitles',
  };
  if (settings.length != keys.length || !keys.every(settings.containsKey)) {
    throw const FormatException(
      'В настройках плеера отсутствуют обязательные значения.',
    );
  }
  const options = <String, Set<String>>{
    'decoder': {'auto', 'safe', 'copy', 'software'},
    'buffer': {'standard', 'increased', 'maximum'},
    'quality': {'auto', 'q1080', 'q720', 'q480'},
    'audioLanguage': {'auto', 'russian', 'english', 'japanese'},
    'voiceLanguage': {'russian', 'japanese'},
    'subtitles': {'auto', 'off', 'russian', 'english', 'japanese'},
  };
  for (final entry in options.entries) {
    if (!entry.value.contains(settings[entry.key])) {
      throw FormatException(
        'В резервной копии обнаружено неверное значение «${entry.key}».',
      );
    }
  }
  final volume = settings['volume'];
  final skip = settings['skipSeconds'];
  final lead = settings['episodeActionLeadSeconds'];
  if (volume is! num || !volume.isFinite || volume < 0 || volume > 100) {
    throw const FormatException(
      'Громкость в резервной копии вне допустимого диапазона.',
    );
  }
  if (skip is! int || skip < 1 || skip > 600) {
    throw const FormatException('Интервал пропуска в резервной копии неверен.');
  }
  if (lead is! int || (lead != 0 && lead != 120)) {
    throw const FormatException(
      'Настройка перехода к следующей серии неверна.',
    );
  }
  if (settings['autoNextEpisode'] is! bool) {
    throw const FormatException('Настройка автоперехода повреждена.');
  }
}

void _validateSources(Map<String, dynamic> settings) {
  const requiredKeys = {
    'metadataEnabled',
    'videoEnabled',
    'metadataOrder',
    'videoOrder',
  };
  if (!requiredKeys.every(settings.containsKey) ||
      settings.keys.any(
        (key) => !requiredKeys.contains(key) && key != 'videoUsage',
      )) {
    throw const FormatException(
      'В настройках источников отсутствуют обязательные значения.',
    );
  }
  for (final key in requiredKeys) {
    final values = settings[key];
    if (values is! List || values.length > 100) {
      throw FormatException('Список «$key» в настройках источников повреждён.');
    }
    final ids = <String>{};
    for (final value in values) {
      if (value is! String ||
          value.isEmpty ||
          value.length > 100 ||
          !ids.add(value)) {
        throw FormatException(
          'В списке «$key» найден повторный или неверный источник.',
        );
      }
    }
  }
  final usage = settings['videoUsage'];
  if (settings.containsKey('videoUsage') && !validSourceUsage(usage)) {
    throw const FormatException('Частота выбора источников повреждена.');
  }
}

void _validateImages(Map<String, dynamic> settings) {
  const keys = {'proxyEnabled', 'preferredProxy'};
  if (settings.length != keys.length || !keys.every(settings.containsKey)) {
    throw const FormatException('Настройки изображений повреждены.');
  }
  if (settings['proxyEnabled'] is! bool) {
    throw const FormatException('Настройка прокси изображений повреждена.');
  }
  final proxy = settings['preferredProxy'];
  if (proxy != null &&
      (proxy is! String ||
          !ImageProxyConfig.proxies.any((item) => item.id == proxy))) {
    throw const FormatException(
      'В резервной копии указан неизвестный прокси изображений.',
    );
  }
}
