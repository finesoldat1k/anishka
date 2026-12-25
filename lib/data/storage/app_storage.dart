import 'dart:convert';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_store.dart';
import 'package:anishka/data/storage/app_config_store.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/data/storage/service_settings_store.dart';
import 'package:anishka/data/storage/theme_repository.dart';
import 'package:anishka/utils/json_utils.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppStorage {
  const AppStorage({
    required this.config,
    required this.themes,
    required this.sourceModules,
  });
  final AppConfigStore config;
  final ThemeRepository themes;
  final SourceModuleStore sourceModules;

  static Future<AppStorage> open(
    SharedPreferences preferences, {
    AppDataFiles? files,
  }) async {
    files ??= await openAppDataFiles(preferences);
    final themes = ThemeRepository(files);
    await themes.initialize();
    final sourceModules = SourceModuleStore(files);
    await sourceModules.initialize();
    await sourceModules.setBundledModules(await _loadBundledSourceModules());
    final knownThemes = themes.themeIds;
    const migratedKey = 'anishka.config.migrated.v2';
    final config = await AppConfigStore.open(
      files: files,
      themeIds: knownThemes,
      migrate: preferences.getBool(migratedKey) == true
          ? null
          : () async {
              final appearance = AppSettingsStore(preferences);
              final playback = PlaybackSettingsStore(preferences);
              final services = ServiceSettingsStore(preferences);
              try {
                await themes.restore(
                  appearance.themes.where((theme) => !theme.builtIn).toList(),
                  replace: false,
                );
                knownThemes.addAll(themes.themeIds);
                return {
                  'appearance': appearance.toAppearanceJson()
                    ..remove('customThemes'),
                  'playback': playback.toBackupJson(),
                  'sources': services.toBackupJson(),
                  'images': appearance.toImageSettingsJson(),
                };
              } finally {
                appearance.dispose();
                playback.dispose();
                services.dispose();
              }
            },
    );
    if (config.saveError == null) await preferences.setBool(migratedKey, true);
    return AppStorage(
      config: config,
      themes: themes,
      sourceModules: sourceModules,
    );
  }

  static Future<List<SourceModule>> _loadBundledSourceModules() async {
    final manifest = asMap(
      jsonDecode(
        await rootBundle.loadString('assets/source_modules/index.json'),
      ),
    );
    if (manifest['format'] != 'anishka.source-modules' ||
        manifest['version'] != 1) {
      throw const FormatException('манифест встроенных js-источников неверен.');
    }
    final result = <SourceModule>[];
    for (final item in asMapList(manifest['modules'])) {
      final asset = asString(item['scriptAsset']);
      if (asset == null || asset.isEmpty) {
        throw const FormatException('у встроенного js-источника нет скрипта.');
      }
      result.add(
        SourceModule.fromJson({
          ...item,
          'script': await rootBundle.loadString(asset),
        }),
      );
    }
    return List.unmodifiable(result);
  }
}
