import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/language_preferences.dart';
import 'package:anishka/ui/core/widgets/playback_preferences.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:anishka/ui/settings/widgets/about_tab.dart';
import 'package:anishka/ui/settings/widgets/appearance_tab.dart';
import 'package:anishka/ui/settings/widgets/data_tab.dart';
import 'package:material_ui/material_ui.dart';

class SettingsContent extends StatelessWidget {
  const SettingsContent({
    super.key,
    required this.index,
    required this.settings,
    required this.playback,
    required this.services,
    required this.stats,
    required this.loadingStats,
    required this.clearing,
    required this.transferringData,
    required this.transferringConfig,
    required this.transferringTheme,
    required this.transferringSourceModule,
    required this.onClearCache,
    required this.onExportBackup,
    required this.onImportBackup,
    required this.onExportConfig,
    required this.onImportConfig,
    required this.onImportTheme,
    required this.onExportTheme,
    required this.onRemoveTheme,
    required this.onCreateTheme,
    required this.onCloneTheme,
    required this.onEditTheme,
    required this.onImportSourceModule,
    required this.onRemoveSourceModule,
  });

  final int index;
  final AppSettingsStore settings;
  final PlaybackSettingsStore playback;
  final AppServices services;
  final CacheStats stats;
  final bool loadingStats;
  final bool clearing;
  final bool transferringData;
  final bool transferringConfig;
  final bool transferringTheme;
  final bool transferringSourceModule;
  final VoidCallback onClearCache;
  final VoidCallback onExportBackup;
  final VoidCallback onImportBackup;
  final VoidCallback onExportConfig;
  final VoidCallback onImportConfig;
  final VoidCallback onImportTheme;
  final VoidCallback onExportTheme;
  final VoidCallback onRemoveTheme;
  final VoidCallback onCreateTheme;
  final VoidCallback onCloneTheme;
  final VoidCallback onEditTheme;
  final VoidCallback onImportSourceModule;
  final void Function(String id) onRemoveSourceModule;

  @override
  Widget build(BuildContext context) => switch (index) {
    0 => AppearanceTab(settings: settings),
    1 => AppearanceTab(
      settings: settings,
      showThemes: true,
      transferringTheme: transferringTheme,
      onImportTheme: onImportTheme,
      onExportTheme: onExportTheme,
      onRemoveTheme: onRemoveTheme,
      onCreateTheme: onCreateTheme,
      onCloneTheme: onCloneTheme,
      onEditTheme: onEditTheme,
    ),
    2 => VideoSettingsTab(settings: playback),
    3 => Column(
      children: [
        PlaybackPreferences(
          settings: playback,
          showPlayback: false,
          showLanguages: false,
        ),
        const SizedBox(height: 12),
        PreferenceCard(
          icon: AppIcons.waveform,
          title: 'язык при выборе озвучки',
          subtitle: 'какие переводы показывать первыми, если в источнике есть оба языка',
          child: PreferenceChoices<MediaLanguage>(
            value: playback.voiceLanguage,
            options: [
              for (final language in [
                MediaLanguage.russian,
                MediaLanguage.japanese,
              ])
                PreferenceOption(
                  key: ValueKey('voice-default-${language.code}'),
                  value: language,
                  title: language.label,
                ),
            ],
            onChanged: playback.setVoiceLanguage,
          ),
        ),
        const SizedBox(height: 12),
        LanguagePreferences(settings: playback, showSubtitles: false),
      ],
    ),
    4 => Column(
      children: [LanguagePreferences(settings: playback, showAudio: false)],
    ),
    5 => Column(
      children: [
        PlaybackPreferences(
          settings: playback,
          showVolume: false,
          showLanguages: false,
        ),
      ],
    ),
    6 => DataTab(
      services: services,
      settings: settings,
      stats: stats,
      loading: loadingStats,
      clearing: clearing,
      transferring: transferringData,
      transferringConfig: transferringConfig,
      onClearCache: onClearCache,
      onExportBackup: onExportBackup,
      onImportBackup: onImportBackup,
      onExportConfig: onExportConfig,
      onImportConfig: onImportConfig,
      transferringSourceModule: transferringSourceModule,
      onImportSourceModule: onImportSourceModule,
      onRemoveSourceModule: onRemoveSourceModule,
      apiCacheCount: services.persistentCacheCount,
    ),
    _ => AboutTab(services: services),
  };
}
