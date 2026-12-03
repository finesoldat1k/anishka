import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader({
    super.key,
    required this.title,
    required this.description,
    this.onReset,
    this.resetLabel,
    required this.resetEnabled,
  });
  final String title;
  final String description;
  final VoidCallback? onReset;
  final String? resetLabel;
  final bool resetEnabled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final titleWidget = Semantics(
        header: true,
        child: Text(
          title,
          style: TextStyle(
            fontFamily: AppFonts.display,
            color: AppColors.text,
            fontSize: 21,
            fontWeight: FontWeight.w500,
            letterSpacing: -.5,
          ),
        ),
      );
      final heading = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleWidget,
          const SizedBox(height: 7),
          Text(description, style: preferenceHintStyle.copyWith(fontSize: 12)),
        ],
      );
      final reset = onReset == null
          ? null
          : TextButton.icon(
              key: const ValueKey('settings-reset'),
              onPressed: !resetEnabled
                  ? null
                  : () {
                      FocusScope.of(context).unfocus();
                      onReset!();
                    },
              icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 15),
              label: Text(resetLabel!),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textMuted,
                textStyle: const TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 12,
                ),
              ),
            );
      if (constraints.maxWidth <
          620 * (MediaQuery.textScalerOf(context).scale(14) / 14)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: titleWidget),
                if (onReset != null) ...[
                  const SizedBox(width: 12),
                  IconButton(
                    key: const ValueKey('settings-reset'),
                    tooltip: resetLabel,
                    onPressed: !resetEnabled
                        ? null
                        : () {
                            FocusScope.of(context).unfocus();
                            onReset!();
                          },
                    icon: AppIcon(
                      AppIcons.arrowCounterClockwise,
                      size: 18,
                      color: resetEnabled
                          ? AppColors.textMuted
                          : AppColors.textFaint,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 7),
            Text(
              description,
              style: preferenceHintStyle.copyWith(fontSize: 12),
            ),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: heading),
          if (reset != null) ...[const SizedBox(width: 20), reset],
        ],
      );
    },
  );
}
