import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/holiday_preference_artwork.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

/// A seasonal feature card that keeps the app's settings controls and palette.
class HolidayPreferences extends StatelessWidget {
  const HolidayPreferences({
    super.key,
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final largeText = scale > 1.4;
    const artwork = SizedBox(
      width: 106,
      height: 104,
      child: HolidayPreferenceArtwork(),
    );
    final header = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppIcon(AppIcons.sparkle, size: 14, color: AppColors.gold),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                'время маленьких чудес',
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 11,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: Color.lerp(AppColors.gold, AppColors.text, .22),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Text(
          'новогодняя атмосфера',
          style: TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 16,
            height: 1.3,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'снег и тёплые огни в приложении',
          style: preferenceHintStyle.copyWith(color: AppColors.textSoft),
        ),
      ],
    );
    final padding = MediaQuery.sizeOf(context).width >= 900 ? 20.0 : 16.0;
    return DecoratedBox(
      key: const ValueKey('holiday-atmosphere-card'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: .035),
            blurRadius: 24,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                  AppColors.planned.withValues(alpha: .09),
                  AppColors.surface,
                ),
                AppColors.surface,
                Color.alphaBlend(
                  AppColors.gold.withValues(alpha: .07),
                  AppColors.surface,
                ),
              ],
              stops: const [0, .5, 1],
            ),
          ),
          child: Stack(
            children: [
              const Positioned.fill(
                child: IgnorePointer(child: HolidayPreferenceBackdrop()),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(padding, 43, padding, padding),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (largeText) ...[
                      const Align(
                        alignment: Alignment.centerRight,
                        child: artwork,
                      ),
                      const SizedBox(height: 4),
                      header,
                    ] else
                      LayoutBuilder(
                        builder: (context, constraints) => Row(
                          children: [
                            Expanded(child: header),
                            const SizedBox(width: 12),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: constraints.maxWidth * .32,
                              ),
                              child: artwork,
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 18),
                    _buildToggle(largeText: largeText, scale: scale),
                  ],
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.fromBorderSide(
                        BorderSide(
                          color: Color.alphaBlend(
                            AppColors.gold.withValues(alpha: .25),
                            AppColors.border,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildToggle({required bool largeText, required double scale}) =>
      Material(
        color: AppColors.backgroundLift.withValues(alpha: .86),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: Color.alphaBlend(
              AppColors.gold.withValues(alpha: enabled ? .2 : .08),
              AppColors.border,
            ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('holiday-decorations-tile'),
          onTap: () => onChanged(!enabled),
          canRequestFocus: false,
          excludeFromSemantics: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: MergeSemantics(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final label = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'праздничное оформление',
                        style: TextStyle(
                          fontFamily: AppFonts.body,
                          fontSize: 13.5,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        enabled ? 'включено' : 'выключено',
                        style: preferenceHintStyle,
                      ),
                    ],
                  );
                  final toggle = Switch.adaptive(
                    key: const ValueKey('holiday-decorations-switch'),
                    value: enabled,
                    activeThumbColor: AppColors.planned,
                    activeTrackColor: AppColors.planned.withValues(alpha: .3),
                    onChanged: onChanged,
                  );
                  if (largeText && constraints.maxWidth < 480 * scale) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        label,
                        const SizedBox(height: 8),
                        Align(alignment: Alignment.centerRight, child: toggle),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: label),
                      const SizedBox(width: 12),
                      toggle,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
}
