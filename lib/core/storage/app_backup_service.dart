import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../config/image_proxy.dart';
import '../services/app_services.dart';
import 'app_settings_store.dart';
import 'library_store.dart';
import 'playback_settings_store.dart';

const _backupFormat = 'anishka-backup';
const _backupVersion = 1;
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

    final settings = _stringMap(
      root['settings'],
      'В резервной копии отсутствуют настройки приложения.',
    );
    const settingKeys = {'appearance', 'playback', 'sources', 'images'};
    if (settings.length != settingKeys.length ||
        !settingKeys.every(settings.containsKey)) {
      throw const FormatException(
        'Структура настроек резервной копии повреждена.',
      );
    }
    final appearance = _stringMap(
      settings['appearance'],
      'Настройки внешнего вида повреждены.',
    );
    AppSettingsStore.validateAppearanceBackup(appearance);
    final playback = _stringMap(
      settings['playback'],
      'Настройки плеера повреждены.',
    );
    _validatePlayback(playback);
    final sources = _stringMap(
      settings['sources'],
      'Настройки источников повреждены.',
    );
    _validateSources(sources);
    final images = _stringMap(
      settings['images'],
      'Настройки изображений повреждены.',
    );
    _validateImages(images);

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
      settings: Map.unmodifiable(settings),
      library: preview,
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
    'settings': {
      'appearance': appearance.toAppearanceJson(),
      'playback': playback.toBackupJson(),
      'sources': services.toBackupJson(),
      'images': appearance.toImageSettingsJson(),
    },
    'library': library.toBackupJson(),
  });

  Future<void> importJson(
    BackupPreview preview, {
    required bool replaceLibrary,
  }) async {
    final settings = preview.settings;
    final appearanceSettings = _stringMap(
      settings['appearance'],
      'Настройки внешнего вида повреждены.',
    );
    final playbackSettings = _stringMap(
      settings['playback'],
      'Настройки плеера повреждены.',
    );
    final sourceSettings = _stringMap(
      settings['sources'],
      'Настройки источников повреждены.',
    );
    final imageSettings = _stringMap(
      settings['images'],
      'Настройки изображений повреждены.',
    );

    appearance.restoreAppearance(appearanceSettings);
    playback.restoreBackup(playbackSettings);
    appearance.restoreImageSettings(imageSettings);
    library.importBackup(preview.library, replace: replaceLibrary);
    await services.restoreBackup(sourceSettings);
  }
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
  const keys = {
    'metadataEnabled',
    'videoEnabled',
    'metadataOrder',
    'videoOrder',
  };
  if (settings.length != keys.length || !keys.every(settings.containsKey)) {
    throw const FormatException(
      'В настройках источников отсутствуют обязательные значения.',
    );
  }
  for (final key in keys) {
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
