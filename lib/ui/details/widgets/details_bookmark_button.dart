import 'dart:async';

import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/app_sheet.dart';
import 'package:anishka/ui/core/widgets/selection_card.dart';
import 'package:material_ui/material_ui.dart';

class DetailsBookmarkButton extends StatefulWidget {
  const DetailsBookmarkButton({
    super.key,
    required this.status,
    required this.onSelected,
    required this.onRemoved,
  });

  final CollectionStatus? status;
  final ValueChanged<CollectionStatus> onSelected;
  final VoidCallback onRemoved;

  @override
  State<DetailsBookmarkButton> createState() => _DetailsBookmarkButtonState();
}

class _DetailsBookmarkButtonState extends State<DetailsBookmarkButton>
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

  void _handlePressStart(PointerDownEvent _) {
    _pressController.forward();
    setState(() => _pressed = true);
  }

  void _handlePressEnd(PointerEvent _) {
    _pressController.reverse();
    setState(() => _pressed = false);
  }

  void _openMenu() {
    unawaited(_showMenu());
  }

  Future<void> _showMenu() async {
    await showAppSheet<void>(
      context,
      title: 'закладка',
      subtitle: 'сохраните тайтл в нужном разделе библиотеки',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in CollectionStatus.values) ...[
            SelectionCard(
              title: item.label,
              subtitle: switch (item) {
                CollectionStatus.planned => 'вернуться к нему позже',
                CollectionStatus.watching => 'продолжить просмотр',
                CollectionStatus.completed => 'уже просмотрено',
              },
              icon: AppIcons.bookmark,
              selected: widget.status == item,
              onTap: () {
                widget.onSelected(item);
                Navigator.of(sheetContext).pop();
              },
            ),
            const SizedBox(height: 8),
          ],
          if (widget.status != null)
            SelectionCard(
              title: 'убрать закладку',
              subtitle: 'удалить тайтл из списка',
              icon: AppIcons.x,
              selected: false,
              onTap: () {
                widget.onRemoved();
                Navigator.of(sheetContext).pop();
              },
            ),
        ],
      ),
    );
    if (mounted) setState(() {});
  }

  Color get _tone => switch (widget.status) {
    CollectionStatus.planned => AppColors.planned,
    CollectionStatus.watching => AppColors.watching,
    CollectionStatus.completed => AppColors.completed,
    null => AppColors.accent,
  };

  @override
  Widget build(BuildContext context) {
    final active = widget.status != null;
    final tone = _tone;

    // Opaque fills only: hover lightens the resting surface, press darkens it.
    // Nothing turns semi-transparent while the button is interactive.
    final Color base;
    if (active) {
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
        ? Color.alphaBlend(Colors.black.withValues(alpha: 0.14), base)
        : base;
    final foreground = active ? AppColors.background : AppColors.text;

    return ScaleTransition(
      scale: _pressAnimation,
      child: Tooltip(
        message: 'закладка',
        child: Material(
          color: Colors.transparent,
          child: AppInkWell(
            onTap: _openMenu,
            borderRadius: BorderRadius.circular(14),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) {
                setState(() => _hovered = false);
                if (_pressed) {
                  _pressController.reverse();
                  setState(() => _pressed = false);
                }
              },
              child: Listener(
                onPointerDown: _handlePressStart,
                onPointerUp: _handlePressEnd,
                onPointerCancel: _handlePressEnd,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 170),
                  curve: Curves.easeOutCubic,
                  constraints: const BoxConstraints(minHeight: 49),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: active
                          ? tone
                          : _hovered
                          ? tone.withValues(alpha: 0.45)
                          : AppColors.borderStrong,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AppIcon(
                        active ? AppIcons.bookmark : AppIcons.bookmarkSimple,
                        size: 17,
                        color: foreground,
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          widget.status?.label ?? 'закладка',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.body,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                            color: foreground,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      AppIcon(
                        AppIcons.caretDown,
                        size: 14,
                        color: active
                            ? AppColors.background.withValues(alpha: 0.72)
                            : AppColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
