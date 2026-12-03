import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:material_ui/material_ui.dart';

/// Shared scaffold and navigation shell for ordinary app pages.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.onBack,
    required this.child,
    this.backgroundColor,
  });

  final VoidCallback onBack;
  final Widget child;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return Scaffold(
      backgroundColor: backgroundColor ?? AppColors.background,
      body: AppBackScope(onBack: onBack, child: child),
    );
  }
}
