import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

/// A small app masthead keeps skipping or closing separate from saving.
class OnboardingHeader extends StatelessWidget {
  const OnboardingHeader({
    super.key,
    required this.revisiting,
    required this.onExit,
  });

  final bool revisiting;
  final VoidCallback? onExit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final narrow = constraints.maxWidth < 500 * scale;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            if (revisiting) const SizedBox(width: 60),
            ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.asset(
                'assets/branding/logo.png',
                width: 40,
                height: 40,
                excludeFromSemantics: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                label: 'анишка, быстрая настройка',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!narrow || scale < 1.5)
                      Text(
                        'анишка',
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.4,
                          color: AppColors.text,
                        ),
                      ),
                    if (!narrow) ...[
                      const SizedBox(height: 4),
                      Text('быстрая настройка', style: preferenceHintStyle),
                    ],
                  ],
                ),
              ),
            ),
            if (!revisiting) ...[
              const SizedBox(width: 12),
              TextButton(
                key: const ValueKey('welcome-secondary'),
                onPressed: onExit,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textMuted,
                  textStyle: const TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: 12,
                  ),
                ),
                child: Text(narrow ? 'позже' : 'настроить позже'),
              ),
            ],
          ],
        ),
      );
    },
  );
}
