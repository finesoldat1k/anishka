import 'package:anishka/data/services/source_modules/source_module_store.dart';
import 'package:anishka/data/storage/app_config_store.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/data/storage/service_settings_store.dart';
import 'package:anishka/data/storage/theme_repository.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppStorage {
  const AppStorage({
    required this.config,
    required this.library,
    required this.themes,
    required this.sourceModules,
  });
  final AppConfigStore config;
  final LibraryStore library;
  final ThemeRepository themes;
  final SourceModuleStore sourceModules;

  /// Release file watchers and finish pending writes before reusing the folder.
  Future<void> close() async {
    try {
      await Future.wait<void>([
        sourceModules.close(),
        themes.close(),
        library.flush(),
        config.flush(),
      ]);
    } finally {
      library.dispose();
      config.dispose();
    }
  }

  static Future<AppStorage> open(
    SharedPreferences preferences, {
    AppDataFiles? files,
    AssetBundle? sourceAssets,
  }) async {
    files ??= await openAppDataFiles(preferences);
    final themes = ThemeRepository(files);
    await themes.initialize();
    final sourceModules = SourceModuleStore(
      files,
      sourceAssets: sourceAssets ?? rootBundle,
    );
    await sourceModules.initialize();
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
      library: await LibraryStore.open(preferences, files: files),
      themes: themes,
      sourceModules: sourceModules,
    );
  }
}
