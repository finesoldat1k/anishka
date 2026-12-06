import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:anishka/ui/core/widgets/video_preferences.dart';
import 'package:anishka/ui/settings/widgets/holiday_preferences.dart';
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
        PreferenceCard(
          title: 'вид каталога',
          subtitle: 'единый вид для каталога, библиотеки и поиска',
          icon: AppIcons.squaresFour,
          child: PreferenceChoices<AnimeViewMode>(
            value: settings.viewMode,
            options: const [
              PreferenceOption(
                value: AnimeViewMode.grid,
                title: 'сетка',
                subtitle: 'крупные постеры и акцент на обложках',
                icon: AppIcons.squaresFour,
              ),
              PreferenceOption(
                value: AnimeViewMode.list,
                title: 'список',
                subtitle: 'больше информации о каждом тайтле',
                icon: AppIcons.list,
              ),
            ],
            onChanged: settings.setViewMode,
          ),
        ),
        const SizedBox(height: 12),
        PreferenceCard(
          title: 'масштабы интерфейса',
          subtitle: 'подберите комфортный размер и расстояния',
          icon: AppIcons.textT,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PreferenceSettingRow(
                title: 'размер текста',
                subtitle: 'дополняет системный размер шрифта',
                child: _AppearanceScaleChoices<AppTextSize>(
                  value: settings.textSize,
                  options: AppTextSize.values,
                  label: (size) => size.label,
                  scale: (size) => size.scale,
                  scaleText: true,
                  onChanged: settings.setTextSize,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Divider(),
              ),
              PreferenceSettingRow(
                title: 'размер значков',
                subtitle: 'кнопки и навигация во всём приложении',
                child: _AppearanceScaleChoices<AppIconSize>(
                  value: settings.iconSize,
                  options: AppIconSize.values,
                  label: (size) => size.label,
                  scale: (size) => size.scale,
                  preview: (size) => Icon(AppIcons.gear, size: 18 * size.scale),
                  onChanged: settings.setIconSize,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Divider(),
              ),
              PreferenceSettingRow(
                title: 'размер карточек аниме',
                subtitle: 'постеры в каталоге и библиотеке',
                child: _AppearanceScaleChoices<AnimeCardSize>(
                  value: settings.animeCardSize,
                  options: AnimeCardSize.values,
                  label: (size) => size.label,
                  scale: (size) => size.scale,
                  preview: (size) => Container(
                    width: 14 * size.scale,
                    height: 20 * size.scale,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: .15),
                      border: Border.all(color: AppColors.textMuted),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  onChanged: settings.setAnimeCardSize,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Divider(),
              ),
              PreferenceSettingRow(
                title: 'плотность интерфейса',
                subtitle: 'расстояния между элементами',
                child: _AppearanceScaleChoices<InterfaceDensity>(
                  value: settings.density,
                  options: InterfaceDensity.values,
                  label: (density) => density.label,
                  scale: (density) => density.scale,
                  onChanged: settings.setDensity,
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}

class _AppearanceScaleChoices<T> extends StatelessWidget {
  const _AppearanceScaleChoices({
    required this.value,
    required this.options,
    required this.label,
    required this.scale,
    required this.onChanged,
    this.preview,
    this.scaleText = false,
  });

  final T value;
  final List<T> options;
  final String Function(T value) label;
  final double Function(T value) scale;
  final ValueChanged<T> onChanged;
  final Widget Function(T value)? preview;
  final bool scaleText;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final option in options)
        PreferenceChip(
          key: ValueKey('appearance-scale-${T.toString()}-$option'),
          label: label(option),
          leading: preview?.call(option),
          fontSize: 12 * (scaleText ? scale(option) : 1),
          padding: EdgeInsets.symmetric(
            horizontal: 10 * scale(option),
            vertical: 8 * scale(option),
          ),
          selected: value == option,
          onPressed: () => onChanged(option),
        ),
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
