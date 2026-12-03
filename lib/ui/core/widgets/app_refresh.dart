import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:material_ui/material_ui.dart';

/// Pull-to-refresh styling and desktop wheel scrolling shared by app pages.
class AppRefresh extends StatelessWidget {
  const AppRefresh({super.key, required this.onRefresh, required this.child});

  final RefreshCallback onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.accentBright,
      backgroundColor: AppColors.surfaceHigh,
      child: AppWheelScroll(child: child),
    );
  }
}
