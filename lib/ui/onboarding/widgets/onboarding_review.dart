import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_navigation_tile.dart';
import 'package:anishka/ui/onboarding/view_models/onboarding_view_model.dart';
import 'package:material_ui/material_ui.dart';

/// Every summary group leads directly back to its settings section.
class OnboardingReview extends StatelessWidget {
  const OnboardingReview({
    super.key,
    required this.model,
    required this.onEdit,
  });

  final OnboardingViewModel model;
  final ValueChanged<int> onEdit;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    key: const ValueKey('welcome-review'),
    title: 'ваши настройки',
    subtitle: 'применятся после сохранения',
    icon: AppIcons.checkCircle,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (id, step, title, subtitle, icon) in [
          ('0', 0, 'тема', model.selectedTheme.name, AppIcons.sparkle),
          (
            '1',
            1,
            'интерфейс',
            '${model.viewMode == AnimeViewMode.grid ? 'сетка' : 'список'} · ${model.textSize.label} текст',
            AppIcons.squaresFour,
          ),
          (
            'holiday',
            1,
            'новогодняя атмосфера',
            model.holidayDecorations
                ? 'включена · снег и огоньки'
                : 'выключена',
            AppIcons.sparkle,
          ),
          (
            '2',
            2,
            'просмотр',
            '${model.quality.label} · аудио: ${model.audioLanguage.label} · субтитры: ${model.subtitles.label}',
            AppIcons.play,
          ),
        ]) ...[
          if (step > 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Divider(),
            ),
          PreferenceNavigationTile(
            key: ValueKey('welcome-review-edit-$id'),
            title: title,
            emphasized: true,
            subtitle: subtitle,
            leading: AppIcon(
              icon,
              size: 20,
              color: id == 'holiday' ? AppColors.gold : null,
            ),
            trailing: AppIcon(
              AppIcons.caretRight,
              size: 16,
              color: AppColors.textMuted,
            ),
            onPressed: model.saving ? null : () => onEdit(step),
          ),
        ],
      ],
    ),
  );
}
