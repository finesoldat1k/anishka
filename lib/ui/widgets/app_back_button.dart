import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../icons/app_icons.dart';

/// Navigation stays in window coordinates, outside centered and scrolling pages.
class AppBackScope extends StatelessWidget {
  const AppBackScope({super.key, required this.onBack, required this.child});

  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      Positioned(
        top: 0,
        left: 0,
        child: SafeArea(
          right: false,
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.only(left: 16, top: 12),
            child: AppBackButton(onPressed: onBack),
          ),
        ),
      ),
    ],
  );
}

class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'назад',
    onPressed: onPressed,
    style: IconButton.styleFrom(
      fixedSize: const Size(48, 48),
      backgroundColor: AppColors.backgroundLift.withValues(alpha: 0.94),
      foregroundColor: AppColors.text,
      side: const BorderSide(color: AppColors.borderStrong),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    icon: const Icon(AppIcons.arrowLeft, size: 22),
  );
}
