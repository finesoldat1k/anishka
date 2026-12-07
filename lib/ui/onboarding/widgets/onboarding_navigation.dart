import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_navigation_tile.dart';
import 'package:material_ui/material_ui.dart';

/// Named setup sections use the same navigation rows as application settings.
class OnboardingNavigation extends StatelessWidget {
  const OnboardingNavigation({
    super.key,
    required this.step,
    required this.onSelected,
    this.compact = false,
  });

  static const sections = [
    ('тема', 'цвета приложения', AppIcons.sparkle),
    ('интерфейс', 'каталог, текст и атмосфера', AppIcons.squaresFour),
    ('просмотр', 'качество, аудио и субтитры', AppIcons.play),
    ('готово', 'проверка выбранного', AppIcons.checkCircle),
  ];

  final int step;
  final ValueChanged<int>? onSelected;
  final bool compact;

  Future<void> _openSections(BuildContext context) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: AppColors.border),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'шаги',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'закрыть список шагов',
                      onPressed: () => Navigator.pop(context),
                      icon: const AppIcon(AppIcons.x, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OnboardingNavigation(
                  step: step,
                  onSelected: (index) => Navigator.pop(context, index),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (context.mounted && selected != null) onSelected?.call(selected);
  }

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppInkWell(
              key: const ValueKey('welcome-sections'),
              label:
                  'шаг ${step + 1} из ${sections.length}: ${sections[step].$1}, все шаги',
              onTap: onSelected == null ? null : () => _openSections(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Text(
                      '${step + 1} / ${sections.length}',
                      style: preferenceHintStyle.copyWith(
                        color: AppColors.planned,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child:
                          MediaQuery.sizeOf(context).width /
                                  (MediaQuery.textScalerOf(context).scale(14) /
                                      14) <
                              160
                          ? const SizedBox.shrink()
                          : Text(
                              sections[step].$1,
                              style: preferenceHintStyle.copyWith(
                                color: AppColors.text,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                    const SizedBox(width: 8),
                    AppIcon(
                      AppIcons.caretDown,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            LinearProgressIndicator(
              value: (step + 1) / sections.length,
              minHeight: 2,
              color: AppColors.planned,
              backgroundColor: AppColors.border,
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < sections.length; index++) ...[
          if (index > 0) const SizedBox(height: 6),
          PreferenceNavigationTile(
            key: ValueKey('welcome-go-$index'),
            title: sections[index].$1,
            subtitle: sections[index].$2,
            leading: AppIcon(sections[index].$3, size: 19),
            selected: step == index,
            onPressed: onSelected == null ? null : () => onSelected!(index),
          ),
        ],
      ],
    );
  }
}
