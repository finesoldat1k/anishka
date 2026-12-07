import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/brand_mark.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:flutter/services.dart' show appBuildName;
import 'package:material_ui/material_ui.dart';

class AboutBrand extends StatelessWidget {
  const AboutBrand({super.key});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.planned.withValues(alpha: 0.16),
            AppColors.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.planned.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          BrandMark(size: 48, showName: false),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'анишка',
                      style: TextStyle(
                        fontFamily: AppFonts.display,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: AppColors.text,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background.withValues(alpha: .4),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        appBuildName ?? '—',
                        style: preferenceHintStyle.copyWith(fontSize: 10.5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('аниме без лишнего', style: preferenceHintStyle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
