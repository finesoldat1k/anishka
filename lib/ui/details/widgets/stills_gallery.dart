import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/details/widgets/stills_viewer.dart';
import 'package:material_ui/material_ui.dart';

/// Horizontal stills gallery for the details page (draggable, no badges).
/// Supports hover expand, press animation, and drag scrolling.
class StillsGallery extends StatefulWidget {
  const StillsGallery({super.key, required this.stills, this.compact = false});

  final List<String> stills;
  final bool compact;

  @override
  State<StillsGallery> createState() => _StillsGalleryState();
}

class _StillsGalleryState extends State<StillsGallery> {
  int? _hoveredIndex;
  int? _pressedIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.stills.isEmpty) return const SizedBox.shrink();

    final height = widget.compact ? 118.0 : 172.0;
    final width = height * 16 / 9;
    final reducedMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);

    return SizedBox(
      height: height,
      child: AppWheelScroll(
        axis: Axis.horizontal,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: widget.stills.length,
          separatorBuilder: (context, index) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final url = widget.stills[index];
            final isHovered = _hoveredIndex == index;
            final isPressed = _pressedIndex == index;

            return MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hoveredIndex = index),
              onExit: (_) => setState(() => _hoveredIndex = null),
              child: Material(
                color: Colors.transparent,
                child: AppInkWell(
                  label: 'открыть кадр ${index + 1} из ${widget.stills.length}',
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _openViewer(context, index),
                  onTapDown: (_) => setState(() => _pressedIndex = index),
                  onTapUp: (_) {
                    setState(() => _pressedIndex = null);
                  },
                  onTapCancel: () => setState(() => _pressedIndex = null),
                  child: AnimatedScale(
                    scale: reducedMotion
                        ? 1
                        : isPressed
                        ? 0.98
                        : isHovered
                        ? 1.02
                        : 1,
                    duration: reducedMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 190),
                    curve: Curves.easeOutCubic,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      width: width,
                      child: Material(
                        color: Colors.transparent,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: AnimatedScale(
                                scale: isHovered && !reducedMotion ? 1.045 : 1,
                                duration: reducedMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 420),
                                curve: Curves.easeOutCubic,
                                child: AppImage(
                                  url: url,
                                  fit: BoxFit.cover,
                                  memCacheWidth: 900,
                                ),
                              ),
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.all(
                                  Radius.circular(12),
                                ),
                                border: Border.fromBorderSide(
                                  BorderSide(color: Color(0x1FFFFFFF)),
                                ),
                              ),
                            ),
                            if (isHovered)
                              Positioned.fill(
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.3),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openViewer(BuildContext context, int index) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (context, animation, secondaryAnimation) => FadeTransition(
          opacity: animation,
          child: StillsViewer(stills: widget.stills, initialIndex: index),
        ),
      ),
    );
  }
}
