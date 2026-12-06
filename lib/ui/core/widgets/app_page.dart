import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/holiday_overlay.dart';
import 'package:material_ui/material_ui.dart';

/// Shared scaffold and navigation shell for ordinary app pages.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.onBack,
    required this.child,
    this.backgroundColor,
    this.extendBodyBehindGarland = false,
    this.showBackButton = true,
  });

  final VoidCallback onBack;
  final Widget child;
  final Color? backgroundColor;
  final bool extendBodyBehindGarland;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Scaffold(
      backgroundColor: backgroundColor ?? AppColors.background,
      body: HolidayOverlay(
        extendBodyBehindGarland: extendBodyBehindGarland,
        child: AppBackScope(
          onBack: onBack,
          showBackButton: showBackButton,
          child: child,
        ),
      ),
    );
  }
}
