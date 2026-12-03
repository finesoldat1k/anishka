import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:material_ui/material_ui.dart';

class StillsViewerControls extends StatelessWidget {
  const StillsViewerControls({
    super.key,
    required this.compact,
    required this.currentIndex,
    required this.count,
    required this.onClose,
    required this.onPrevious,
    required this.onNext,
  });

  final bool compact;
  final int currentIndex;
  final int count;
  final VoidCallback onClose;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        right: compact ? 10 : 16,
        top: compact ? 10 : 16,
        child: SafeArea(
          bottom: false,
          child: Material(
            color: Colors.black.withValues(alpha: 0.45),
            shape: const CircleBorder(),
            child: AppInkWell(
              tooltip: 'закрыть просмотрщик (Esc)',
              customBorder: const CircleBorder(),
              onTap: onClose,
              child: const SizedBox(
                width: 44,
                height: 44,
                child: AppIcon(AppIcons.x, size: 22, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        top: compact ? 20 : 26,
        left: 20,
        right: 76,
        child: SafeArea(
          bottom: false,
          child: Semantics(
            liveRegion: true,
            child: Text(
              count == 0 ? 'нет кадров' : '${currentIndex + 1} / $count',
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          ),
        ),
      ),
      if (onPrevious case final previous?)
        _ViewerArrow(compact: compact, forward: false, onTap: previous),
      if (onNext case final next?)
        _ViewerArrow(compact: compact, forward: true, onTap: next),
    ],
  );
}

/// Navigation stays below the header and above the thumbnail rail.
class _ViewerArrow extends StatelessWidget {
  const _ViewerArrow({
    required this.compact,
    required this.forward,
    required this.onTap,
  });

  final bool compact;
  final bool forward;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Positioned(
    left: forward ? null : 0,
    right: forward ? 0 : null,
    top: compact ? 68 : 80,
    bottom: compact ? 110 : 140,
    child: Material(
      color: Colors.transparent,
      child: AppInkWell(
        tooltip: forward ? 'следующий кадр (→)' : 'предыдущий кадр (←)',
        onTap: onTap,
        child: Container(
          width: compact ? 56 : 80,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 16),
          alignment: forward ? Alignment.centerRight : Alignment.centerLeft,
          child: AppIcon(
            forward ? AppIcons.caretRight : AppIcons.caretLeft,
            size: compact ? 36 : 48,
            color: Colors.white.withValues(alpha: 0.85),
          ),
        ),
      ),
    ),
  );
}
