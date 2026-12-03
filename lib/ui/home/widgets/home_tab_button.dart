import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/home/models/home_tab.dart';
import 'package:material_ui/material_ui.dart';

class HomeTabButton extends StatefulWidget {
  const HomeTabButton({
    super.key,
    required this.tab,
    required this.selected,
    required this.count,
    required this.compact,
    required this.onTap,
  });

  final HomeTab tab;
  final bool selected;
  final int count;
  final bool compact;
  final VoidCallback onTap;

  @override
  State<HomeTabButton> createState() => _HomeTabButtonState();
}

class _HomeTabButtonState extends State<HomeTabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final countVisible = widget.count > 0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        child: AppInkWell(
          selected: selected,
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsets.symmetric(
              horizontal: widget.compact ? 13 : 10,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              gradient: selected
                  ? LinearGradient(
                      colors: [
                        AppColors.accent.withValues(alpha: 0.24),
                        AppColors.accentDeep.withValues(alpha: 0.12),
                      ],
                    )
                  : null,
              color: selected
                  ? null
                  : _hovered
                  ? AppColors.surfaceHigh.withValues(alpha: 0.7)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? AppColors.accent.withValues(alpha: 0.45)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(
                  widget.tab.icon,
                  size: 16,
                  color: selected
                      ? AppColors.accentBright
                      : AppColors.textMuted,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    widget.tab.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      fontSize: widget.compact ? 12.5 : 12,
                      color: selected ? AppColors.text : AppColors.textSoft,
                    ),
                  ),
                ),
                if (countVisible) ...[
                  const SizedBox(width: 6),
                  Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.accent.withValues(alpha: 0.28)
                          : AppColors.background.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected
                            ? AppColors.accent.withValues(alpha: 0.35)
                            : AppColors.border,
                      ),
                    ),
                    child: Text(
                      '${widget.count}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? AppColors.accentBright
                            : AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
