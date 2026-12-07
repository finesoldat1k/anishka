import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/onboarding/view_models/onboarding_view_model.dart';
import 'package:material_ui/material_ui.dart';

/// Only back and the next action stay fixed while the choices scroll.
class OnboardingFooter extends StatelessWidget {
  const OnboardingFooter({
    super.key,
    required this.model,
    required this.revisiting,
    required this.onBack,
    required this.onNext,
    this.returnToReview = false,
  });

  final OnboardingViewModel model;
  final bool revisiting;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final bool returnToReview;

  @override
  Widget build(BuildContext context) {
    final last = model.step == OnboardingViewModel.stepCount - 1;
    final label = model.error != null && last
        ? 'повторить'
        : returnToReview
        ? 'к итогу'
        : last
        ? (revisiting ? 'готово' : 'начать')
        : 'далее';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (model.error case final error?) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: preferenceHintStyle.copyWith(
                      color: AppColors.danger,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                  final wide = constraints.maxWidth >= 620 * scale;
                  final stacked = scale > 2 && constraints.maxWidth < 500;
                  final next = FilledButton(
                    key: const ValueKey('welcome-next'),
                    onPressed: model.saving ? null : onNext,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.text,
                      foregroundColor: AppColors.background,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (model.saving)
                          const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else if (!stacked)
                          AppIcon(
                            last ? AppIcons.check : AppIcons.arrowRight,
                            size: 18,
                            color: AppColors.background,
                          ),
                        if (model.saving || !stacked) const SizedBox(width: 10),
                        Flexible(
                          child: Text(label, textAlign: TextAlign.center),
                        ),
                      ],
                    ),
                  );
                  if (stacked && model.step > 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AppBackButton(
                            key: const ValueKey('welcome-back'),
                            onPressed: model.saving ? null : onBack,
                          ),
                        ),
                        const SizedBox(height: 8),
                        next,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      if (model.step > 0) ...[
                        AppBackButton(
                          key: const ValueKey('welcome-back'),
                          onPressed: model.saving ? null : onBack,
                        ),
                        const SizedBox(width: 12),
                      ],
                      if (wide) ...[
                        Expanded(
                          child: Text(
                            'шаг ${model.step + 1} из ${OnboardingViewModel.stepCount}',
                            style: preferenceHintStyle,
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(width: 220, child: next),
                      ] else
                        Expanded(child: next),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
