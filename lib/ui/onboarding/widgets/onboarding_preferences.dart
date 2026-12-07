import 'package:anishka/ui/core/widgets/appearance_scale_preferences.dart';
import 'package:anishka/ui/core/widgets/catalog_view_preferences.dart';
import 'package:anishka/ui/core/widgets/holiday_preferences.dart';
import 'package:anishka/ui/core/widgets/language_preferences.dart';
import 'package:anishka/ui/core/widgets/quality_preferences.dart';
import 'package:anishka/ui/core/widgets/theme_choices.dart';
import 'package:anishka/ui/onboarding/view_models/onboarding_view_model.dart';
import 'package:material_ui/material_ui.dart';

/// The actual settings blocks, connected to the wizard's unsaved choices.
class OnboardingPreferences extends StatelessWidget {
  const OnboardingPreferences({super.key, required this.model});

  final OnboardingViewModel model;

  @override
  Widget build(BuildContext context) => AbsorbPointer(
    absorbing: model.saving,
    child: switch (model.step) {
      0 => ThemeChoices(
        title: 'палитры приложения',
        themes: model.themes,
        selectedId: model.themeId,
        onSelect: model.setTheme,
      ),
      1 => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HolidayPreferences(
            enabled: model.holidayDecorations,
            onChanged: model.setHolidayDecorations,
          ),
          const SizedBox(height: 12),
          CatalogViewPreferences(
            value: model.viewMode,
            onChanged: model.setViewMode,
          ),
          const SizedBox(height: 12),
          AppearanceScalePreferences(
            textSize: model.textSize,
            onTextSizeChanged: model.setTextSize,
          ),
        ],
      ),
      _ => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QualityPreferences(value: model.quality, onChanged: model.setQuality),
          const SizedBox(height: 12),
          AudioLanguagePreferences(
            value: model.audioLanguage,
            onChanged: model.setAudioLanguage,
          ),
          const SizedBox(height: 12),
          SubtitleLanguagePreferences(
            value: model.subtitles,
            onChanged: model.setSubtitles,
          ),
        ],
      ),
    },
  );
}
