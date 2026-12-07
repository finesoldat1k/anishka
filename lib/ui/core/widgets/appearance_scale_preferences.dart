import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

/// The settings scale card; setup can expose just the text size control.
class AppearanceScalePreferences extends StatelessWidget {
  const AppearanceScalePreferences({
    super.key,
    required this.textSize,
    required this.onTextSizeChanged,
    this.iconSize,
    this.onIconSizeChanged,
    this.animeCardSize,
    this.onAnimeCardSizeChanged,
    this.density,
    this.onDensityChanged,
  });

  final AppTextSize textSize;
  final ValueChanged<AppTextSize> onTextSizeChanged;
  final AppIconSize? iconSize;
  final ValueChanged<AppIconSize>? onIconSizeChanged;
  final AnimeCardSize? animeCardSize;
  final ValueChanged<AnimeCardSize>? onAnimeCardSizeChanged;
  final InterfaceDensity? density;
  final ValueChanged<InterfaceDensity>? onDensityChanged;

  @override
  Widget build(BuildContext context) {
    final rows = [
      PreferenceSettingRow(
        title: 'размер текста',
        subtitle: 'дополняет системный размер шрифта',
        child: _AppearanceScaleChoices<AppTextSize>(
          value: textSize,
          options: AppTextSize.values,
          label: (size) => size.label,
          scale: (size) => size.scale,
          scaleText: true,
          onChanged: onTextSizeChanged,
        ),
      ),
      if (iconSize != null && onIconSizeChanged != null)
        PreferenceSettingRow(
          title: 'размер значков',
          subtitle: 'кнопки и навигация во всём приложении',
          child: _AppearanceScaleChoices<AppIconSize>(
            value: iconSize!,
            options: AppIconSize.values,
            label: (size) => size.label,
            scale: (size) => size.scale,
            preview: (size) => Icon(AppIcons.gear, size: 18 * size.scale),
            onChanged: onIconSizeChanged!,
          ),
        ),
      if (animeCardSize != null && onAnimeCardSizeChanged != null)
        PreferenceSettingRow(
          title: 'размер карточек аниме',
          subtitle: 'постеры в каталоге и библиотеке',
          child: _AppearanceScaleChoices<AnimeCardSize>(
            value: animeCardSize!,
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
            onChanged: onAnimeCardSizeChanged!,
          ),
        ),
      if (density != null && onDensityChanged != null)
        PreferenceSettingRow(
          title: 'плотность интерфейса',
          subtitle: 'расстояния между элементами',
          child: _AppearanceScaleChoices<InterfaceDensity>(
            value: density!,
            options: InterfaceDensity.values,
            label: (density) => density.label,
            scale: (density) => density.scale,
            onChanged: onDensityChanged!,
          ),
        ),
    ];
    return PreferenceCard(
      title: 'масштабы интерфейса',
      subtitle: rows.length == 1
          ? 'подберите комфортный размер текста'
          : 'подберите комфортный размер и расстояния',
      icon: AppIcons.textT,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            if (index > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Divider(),
              ),
            rows[index],
          ],
        ],
      ),
    );
  }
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
