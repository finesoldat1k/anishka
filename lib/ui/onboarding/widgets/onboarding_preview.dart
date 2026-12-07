import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/holiday_overlay.dart';
import 'package:anishka/ui/core/widgets/theme_artwork.dart';
import 'package:anishka/ui/onboarding/view_models/onboarding_view_model.dart';
import 'package:material_ui/material_ui.dart';

/// Reuses the settings palette artwork and samples the selected text size.
class OnboardingPreview extends StatelessWidget {
  const OnboardingPreview({super.key, required this.model});

  final OnboardingViewModel model;

  @override
  Widget build(BuildContext context) {
    final palette = model.selectedTheme.palette;
    final media = MediaQuery.of(context);
    final artwork = ThemeArtwork(
      key: ValueKey('welcome-preview-${model.viewMode.name}'),
      palette: palette,
      viewMode: model.viewMode,
    );
    return Semantics(
      image: true,
      label:
          'предпросмотр: тема ${model.selectedTheme.name}, ${model.viewMode == AnimeViewMode.grid ? 'сетка' : 'список'}, ${model.textSize.label} текст, новогоднее оформление ${model.holidayDecorations ? 'включено' : 'выключено'}',
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('welcome-appearance-preview'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Color(palette['background']),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Color(palette['border-strong'])),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'предпросмотр',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: 11,
                color: Color(palette['text-muted']),
              ),
            ),
            const SizedBox(height: 12),
            if (model.holidayDecorations)
              HolidayDecorationPreview(child: artwork)
            else
              artwork,
            const SizedBox(height: 16),
            MediaQuery(
              data: media.copyWith(
                textScaler: _PreviewTextScaler(
                  media.textScaler,
                  model.previewTextScale,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'аниме на вечер',
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                      color: Color(palette['text']),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'находите новые истории и продолжайте смотреть любимые.',
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: 12,
                      height: 1.5,
                      color: Color(palette['text-muted']),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '${model.selectedTheme.name} · ${model.textSize.label} текст',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: 10.5,
                height: 1.4,
                color: Color(palette['planned']),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewTextScaler extends TextScaler {
  _PreviewTextScaler(this.base, this.factor)
    : textScaleFactor = base.scale(14) / 14 * factor;

  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @override
  final double textScaleFactor;
}
