import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/language_preferences.dart';
import 'package:anishka/ui/core/widgets/playback_preferences.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:anishka/ui/settings/view_models/settings_view_model.dart';
import 'package:anishka/ui/settings/widgets/about_tab.dart';
import 'package:anishka/ui/settings/widgets/appearance_tab.dart';
import 'package:anishka/ui/settings/widgets/data_tab.dart';
import 'package:anishka/ui/settings/widgets/library_tab.dart';
import 'package:anishka/ui/settings/widgets/sources_tab.dart';
import 'package:material_ui/material_ui.dart';

class SettingsContent extends StatelessWidget {
  const SettingsContent({
    super.key,
    required this.index,
    required this.model,
    required this.settings,
    required this.playback,
    required this.services,
    required this.onImportBackup,
    required this.onImportConfig,
    required this.onImportTheme,
    required this.onRemoveTheme,
    required this.onCreateTheme,
    required this.onCloneTheme,
    required this.onEditTheme,
  });

  final int index;
  final SettingsViewModel model;
  final AppSettingsStore settings;
  final PlaybackSettingsStore playback;
  final AppServices services;
  final VoidCallback onImportBackup;
  final VoidCallback onImportConfig;
  final VoidCallback onImportTheme;
  final VoidCallback onRemoveTheme;
  final VoidCallback onCreateTheme;
  final VoidCallback onCloneTheme;
  final VoidCallback onEditTheme;

  bool get _transferring => model.transferringData || model.transferringConfig;

  @override
  Widget build(BuildContext context) => switch (index) {
    0 => AppearanceTab(settings: settings),
    1 => AppearanceTab(
      settings: settings,
      showThemes: true,
      transferringTheme: model.transferringTheme,
      onImportTheme: onImportTheme,
      onExportTheme: model.exportTheme,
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
          subtitle: 'какие переводы показывать для нового аниме. при продолжении выбирается язык последней озвучки.',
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
    6 => LibraryTab(
      busy: _transferring,
      onExport: model.exportBackup,
      onImport: onImportBackup,
    ),
    7 => SourcesTab(
      services: services,
      busy: model.transferringSourceModule,
      onReload: model.reloadSources,
      onImport: model.importSourceModule,
      onRemove: model.removeSourceModule,
      onResetUsage: _transferring ? null : model.resetSourceUsage,
    ),
    8 => DataTab(
      settings: settings,
      stats: model.stats,
      loading: model.loadingStats,
      clearing: model.clearing,
      transferring: _transferring,
      onClearCache: model.clearCache,
      onExportConfig: model.exportConfig,
      onImportConfig: onImportConfig,
      apiCacheCount: services.persistentCacheCount,
    ),
    _ => AboutTab(services: services),
  };
}
