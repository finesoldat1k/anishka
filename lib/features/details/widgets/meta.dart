import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

class DetailsMetaLine extends StatelessWidget {
  const DetailsMetaLine({
    super.key,
    required this.label,
    required this.value,
    required this.compact,
  });

  final String label;
  final String value;
  final bool compact;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$label ',
          style: TextStyle(
            fontFamily: AppFonts.body,
            fontSize: compact ? 12 : 13,
            height: 1.5,
            color: AppColors.textMuted.withValues(alpha: 0.8),
          ),
        ),
        TextSpan(
          text: value,
          style: TextStyle(
            fontFamily: AppFonts.body,
            fontSize: compact ? 12 : 13,
            height: 1.5,
            color: AppColors.textSoft,
          ),
        ),
      ],
    ),
  );
}
