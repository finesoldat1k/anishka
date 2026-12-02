import 'package:shared_preferences/shared_preferences.dart';

import 'app_config_store.dart';
import 'app_data_files.dart';
import 'app_settings_store.dart';
import 'playback_settings_store.dart';
import 'service_settings_store.dart';
import 'theme_repository.dart';

class AppStorage {
  const AppStorage({required this.config, required this.themes});
  final AppConfigStore config;
  final ThemeRepository themes;

  static Future<AppStorage> open(
    SharedPreferences preferences, {
    AppDataFiles? files,
  }) async {
    files ??= await openAppDataFiles(preferences);
    final themes = ThemeRepository(files);
    await themes.initialize();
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
    return AppStorage(config: config, themes: themes);
  }
}
