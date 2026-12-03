import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:material_ui/material_ui.dart';

/// Semantic colour of an action. Grey is the resting state; the tone only
/// becomes visible when the action is active or hovered.
enum GradientButtonTone {
  neutral,
  play,
  favorite,
  planned,
  watching,
  completed,
  danger,
  trailer,
}

class GradientButton extends StatefulWidget {
  const GradientButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.expand = false,
    this.ghost = false,
    this.primary = false,
    this.tone = GradientButtonTone.neutral,
    this.active = false,
    this.height = 48,
    this.badge,
    this.autofocus = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool expand;
  final bool ghost;

  /// High-emphasis neutral button (used for the main "play" action).
  final bool primary;
  final GradientButtonTone tone;
  final bool active;
  final double height;
  final Widget? badge;
  final bool autofocus;

  @override
  State<GradientButton> createState() => _GradientButtonState();
}

class _GradientButtonState extends State<GradientButton>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  late final AnimationController _pressController;
  late final Animation<double> _pressAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      duration: const Duration(milliseconds: 100),
      vsync: this,
    );
    _pressAnimation = Tween<double>(begin: 1.0, end: 0.97).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) {
    if (widget.onTap != null) {
      _pressController.forward();
      setState(() => _pressed = true);
    }
  }

  void _handleTapUp(TapUpDetails _) {
    _pressController.reverse();
    setState(() => _pressed = false);
  }

  void _handleTapCancel() {
    _pressController.reverse();
    setState(() => _pressed = false);
  }

  Color get _toneColor => switch (widget.tone) {
    GradientButtonTone.play => AppColors.planned, // Purple for play button
    GradientButtonTone.favorite => AppColors.favorite,
    GradientButtonTone.planned => AppColors.planned,
    GradientButtonTone.watching => AppColors.watching,
    GradientButtonTone.completed => AppColors.completed,
    GradientButtonTone.danger => AppColors.danger,
    GradientButtonTone.trailer => AppColors.trailer,
    GradientButtonTone.neutral => AppColors.accent,
  };

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final tone = _toneColor;
    final primary = widget.primary && !widget.ghost;

    final foreground = primary || widget.active
        ? AppColors.background
        : AppColors.text;
    final iconColor = foreground;

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          AppIcon(widget.icon, size: 18, color: iconColor),
          const SizedBox(width: 9),
        ],
        Flexible(
          child: Text(
            widget.label.toLowerCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontWeight: FontWeight.w600,
              fontSize: 13,
              letterSpacing: 0.1,
              color: foreground,
            ),
          ),
        ),
        if (widget.badge != null) ...[const SizedBox(width: 9), widget.badge!],
      ],
    );

    // Opaque fills only. Hover lightens the surface a little, press darkens
    // it — the button never fades out while it is interactive.
    final Color base;
    if (primary) {
      base = _hovered ? const Color(0xFFE4E4E7) : AppColors.text;
    } else if (widget.active) {
      base = _hovered
          ? Color.alphaBlend(Colors.white.withValues(alpha: 0.08), tone)
          : tone;
    } else {
      base = _hovered
          ? Color.alphaBlend(
              tone.withValues(alpha: 0.14),
              AppColors.surfaceHigh,
            )
          : AppColors.surfaceHigh;
    }
    final background = _pressed
        ? Color.alphaBlend(
            Colors.black.withValues(alpha: primary ? 0.16 : 0.12),
            base,
          )
        : base;

    final decoration = BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: widget.active
            ? tone
            : _hovered
            ? tone.withValues(alpha: 0.45)
            : AppColors.borderStrong,
      ),
      boxShadow: primary && _hovered
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ]
          : null,
    );

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) {
        setState(() => _hovered = false);
        if (_pressed) {
          _pressController.reverse();
          setState(() => _pressed = false);
        }
      },
      child: AnimatedScale(
        scale: _hovered && enabled ? 1.012 : 1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: enabled ? 1 : 0.45,
          duration: const Duration(milliseconds: 160),
          child: ScaleTransition(
            scale: _pressAnimation,
            child: Material(
              color: Colors.transparent,
              child: AppInkWell(
                onTap: widget.onTap,
                onTapDown: _handleTapDown,
                onTapUp: _handleTapUp,
                onTapCancel: _handleTapCancel,
                borderRadius: BorderRadius.circular(14),
                autofocus: widget.autofocus,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  constraints: BoxConstraints(minHeight: widget.height),
                  width: widget.expand ? double.infinity : null,
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.expand ? 20 : 22,
                    vertical: 12,
                  ),
                  decoration: decoration,
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
