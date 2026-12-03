import 'package:material_ui/material_ui.dart';

/// Native activation and traversal with a focus ring above decorated children.
class AppInkWell extends StatefulWidget {
  const AppInkWell({
    super.key,
    required this.child,
    this.onTap,
    this.onTapDown,
    this.onTapUp,
    this.onTapCancel,
    this.borderRadius,
    this.customBorder,
    this.label,
    this.tooltip,
    this.selected,
    this.autofocus = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final GestureTapDownCallback? onTapDown;
  final GestureTapUpCallback? onTapUp;
  final GestureTapCancelCallback? onTapCancel;
  final BorderRadius? borderRadius;
  final ShapeBorder? customBorder;
  final String? label;
  final String? tooltip;
  final bool? selected;
  final bool autofocus;

  @override
  State<AppInkWell> createState() => _AppInkWellState();
}

class _AppInkWellState extends State<AppInkWell> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_highlightChanged);
  }

  void _highlightChanged(FocusHighlightMode mode) {
    if (_focused) setState(() {});
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_highlightChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showFocus =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final side = BorderSide(
      color: showFocus ? Colors.white : Colors.transparent,
      width: showFocus ? 3 : 2,
    );
    final result = Semantics(
      button: true,
      label: widget.label ?? widget.tooltip,
      selected: widget.selected,
      enabled: widget.onTap != null,
      child: Container(
        foregroundDecoration: ShapeDecoration(
          shape: widget.customBorder is CircleBorder
              ? CircleBorder(side: side)
              : RoundedRectangleBorder(
                  borderRadius:
                      widget.borderRadius ?? BorderRadius.circular(12),
                  side: side,
                ),
          shadows: showFocus
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 0,
                    spreadRadius: 3,
                  ),
                ]
              : const [],
        ),
        child: InkWell(
          onTap: widget.onTap,
          onTapDown: widget.onTapDown,
          onTapUp: widget.onTapUp,
          onTapCancel: widget.onTapCancel,
          onFocusChange: (value) => setState(() => _focused = value),
          autofocus: widget.autofocus,
          borderRadius: widget.borderRadius,
          customBorder: widget.customBorder,
          child: widget.child,
        ),
      ),
    );
    return widget.tooltip == null
        ? result
        : Tooltip(
            message: widget.tooltip!,
            excludeFromSemantics: true,
            child: result,
          );
  }
}
