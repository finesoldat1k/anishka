import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

/// Search and translation filters for the voiceover catalog.
///
/// The page owns filter state and applies changes; this widget only renders
/// the current selection and reports user actions through callbacks.
class VoiceoverFilters extends StatelessWidget {
  const VoiceoverFilters({
    super.key,
    required this.sources,
    required this.language,
    required this.kind,
    required this.onLanguageChanged,
    required this.onKindChanged,
    required this.searchController,
    required this.onQueryChanged,
    required this.onReset,
  });

  final List<AnimeSource> sources;
  final MediaLanguage? language;
  final TranslationKind? kind;
  final ValueChanged<MediaLanguage?> onLanguageChanged;
  final ValueChanged<TranslationKind?> onKindChanged;
  final TextEditingController searchController;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final languages = MediaLanguage.values
        .where(
          (value) => sources.any(
            (source) => source.voiceover.translation.audioLanguage == value,
          ),
        )
        .toList();
    final kinds = TranslationKind.values
        .where(
          (value) => sources.any(
            (source) => source.voiceover.translation.kind == value,
          ),
        )
        .toList();

    return PreferenceCard(
      title: 'варианты просмотра',
      subtitle: 'язык аудио и тип перевода',
      icon: AppIcons.funnel,
      trailing:
          language != null || kind != null || searchController.text.isNotEmpty
          ? IconButton(
              tooltip: 'сбросить фильтры',
              icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 18),
              onPressed: onReset,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final scrollable = constraints.maxWidth < 480 * scale;
              final audio = _FilterGroup(
                label: 'язык аудио',
                scrollable: scrollable,
                children: [
                  PreferenceChip(
                    label: 'все',
                    selected: language == null,
                    onPressed: () => onLanguageChanged(null),
                  ),
                  for (final value in languages)
                    PreferenceChip(
                      key: ValueKey('audio-filter-${value.code}'),
                      label: value.label,
                      selected: language == value,
                      onPressed: () => onLanguageChanged(value),
                    ),
                ],
              );
              final translations = _FilterGroup(
                label: 'тип перевода',
                scrollable: scrollable,
                children: [
                  PreferenceChip(
                    label: 'все',
                    selected: kind == null,
                    onPressed: () => onKindChanged(null),
                  ),
                  for (final value in kinds)
                    PreferenceChip(
                      key: ValueKey('translation-filter-${value.name}'),
                      label: value.label,
                      selected: kind == value,
                      onPressed: () => onKindChanged(value),
                    ),
                ],
              );
              if (constraints.maxWidth >= 740 * scale) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: audio),
                    const SizedBox(width: 24),
                    Expanded(child: translations),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [audio, const SizedBox(height: 16), translations],
              );
            },
          ),
          if (sources.length > 6) ...[
            const SizedBox(height: 16),
            _VoiceSearch(
              controller: searchController,
              onChanged: onQueryChanged,
            ),
          ],
        ],
      ),
    );
  }
}

class _VoiceSearch extends StatelessWidget {
  const _VoiceSearch({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    style: TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 13,
      color: AppColors.text,
    ),
    decoration: InputDecoration(
      isDense: true,
      hintText: 'найти студию или перевод',
      fillColor: AppColors.backgroundLift,
      prefixIcon: AppIcon(
        AppIcons.magnifyingGlass,
        size: 18,
        color: AppColors.textMuted,
      ),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'очистить поиск',
              onPressed: () {
                controller.clear();
                onChanged('');
              },
              icon: const AppIcon(AppIcons.x, size: 17),
            ),
    ),
  );
}

class _FilterGroup extends StatelessWidget {
  const _FilterGroup({
    required this.label,
    required this.children,
    this.scrollable = false,
  });

  final String label;
  final List<Widget> children;
  final bool scrollable;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: AppColors.textMuted,
        ),
      ),
      const SizedBox(height: 8),
      if (scrollable)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(spacing: 8, children: children),
        )
      else
        Wrap(spacing: 8, runSpacing: 8, children: children),
    ],
  );
}
