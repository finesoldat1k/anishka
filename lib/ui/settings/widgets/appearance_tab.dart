import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/widgets/appearance_scale_preferences.dart';
import 'package:anishka/ui/core/widgets/catalog_view_preferences.dart';
import 'package:anishka/ui/core/widgets/holiday_preferences.dart';
import 'package:anishka/ui/core/widgets/video_preferences.dart';
import 'package:anishka/ui/settings/widgets/themes_settings.dart';
import 'package:material_ui/material_ui.dart';

/// Appearance settings tab; preference values and actions are owned by the page.
class AppearanceTab extends StatelessWidget {
  const AppearanceTab({
    super.key,
    required this.settings,
    this.showThemes = false,
    this.transferringTheme = false,
    this.onImportTheme,
    this.onExportTheme,
    this.onRemoveTheme,
    this.onCreateTheme,
    this.onCloneTheme,
    this.onEditTheme,
  });

  final AppSettingsStore settings;
  final bool transferringTheme;
  final bool showThemes;
  final VoidCallback? onImportTheme;
  final VoidCallback? onExportTheme;
  final VoidCallback? onRemoveTheme;
  final VoidCallback? onCreateTheme;
  final VoidCallback? onCloneTheme;
  final VoidCallback? onEditTheme;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (showThemes)
        ThemesSettings(
          settings: settings,
          busy: transferringTheme,
          onCreate: onCreateTheme,
          onClone: onCloneTheme,
          onEdit: onEditTheme,
          onImport: onImportTheme,
          onExport: onExportTheme,
          onRemove: onRemoveTheme,
        ),
      if (!showThemes) ...[
        HolidayPreferences(
          enabled: settings.holidayDecorations,
          onChanged: settings.setHolidayDecorations,
        ),
        const SizedBox(height: 12),
        CatalogViewPreferences(
          value: settings.viewMode,
          onChanged: settings.setViewMode,
        ),
        const SizedBox(height: 12),
        AppearanceScalePreferences(
          textSize: settings.textSize,
          onTextSizeChanged: settings.setTextSize,
          iconSize: settings.iconSize,
          onIconSizeChanged: settings.setIconSize,
          animeCardSize: settings.animeCardSize,
          onAnimeCardSizeChanged: settings.setAnimeCardSize,
          density: settings.density,
          onDensityChanged: settings.setDensity,
        ),
      ],
    ],
  );
}

class VideoSettingsTab extends StatelessWidget {
  const VideoSettingsTab({super.key, required this.settings});

  final PlaybackSettingsStore settings;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [VideoPreferences(settings: settings)],
  );
}
