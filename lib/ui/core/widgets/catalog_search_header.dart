import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the search entry aligned beside the leading navigation control.
class CatalogSearchHeader extends StatelessWidget {
  const CatalogSearchHeader({super.key, required this.field, this.action});

  final Widget field;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = pagePadding(size.width);
    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 12, padding, 10),
      child: Row(
        children: [
          SizedBox(width: 48, height: 48, child: action),
          const SizedBox(width: 12),
          Expanded(child: field),
        ],
      ),
    );
  }
}

/// Shared geometry for the home search entry and the editable search field.
class SearchFieldSurface extends StatelessWidget {
  const SearchFieldSurface({
    super.key,
    required this.child,
    this.focused = false,
    this.trailing,
  });

  final Widget child;
  final bool focused;
  final Widget? trailing;

  static TextStyle get textStyle => TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.3,
    height: 1.4,
    color: AppColors.text,
  );

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 48),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: AppColors.surface.withValues(alpha: 0.74),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: focused
              ? AppColors.planned.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.28),
          blurRadius: 22,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    foregroundDecoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: focused
            ? AppColors.planned.withValues(alpha: 0.55)
            : AppColors.border,
      ),
    ),
    child: Row(
      children: [
        AppIcon(AppIcons.magnifyingGlass, size: 19, color: AppColors.textMuted),
        const SizedBox(width: 11),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: child,
          ),
        ),
        ?trailing,
      ],
    ),
  );
}
