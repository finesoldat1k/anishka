import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:material_ui/material_ui.dart';

class StillsThumbnails extends StatelessWidget {
  const StillsThumbnails({
    super.key,
    required this.stills,
    required this.currentIndex,
    required this.compact,
    required this.controller,
    required this.onSelected,
  });

  final List<String> stills;
  final int currentIndex;
  final bool compact;
  final ScrollController controller;
  final ValueChanged<int> onSelected;

  static double itemWidth(bool compact) => compact ? 76 : 96;
  static double itemSpacing(bool compact) => compact ? 6 : 8;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      height: compact ? 110 : 140,
      padding: EdgeInsets.fromLTRB(
        compact ? 10 : 16,
        compact ? 8 : 12,
        compact ? 10 : 16,
        compact ? 8 : 12,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withValues(alpha: 0.95),
            Colors.black.withValues(alpha: 0.55),
            Colors.transparent,
          ],
          stops: const [0, 0.4, 1],
        ),
      ),
      child: ListView.separated(
        controller: controller,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: stills.length,
        separatorBuilder: (context, index) =>
            SizedBox(width: itemSpacing(compact)),
        itemBuilder: (context, index) {
          final current = index == currentIndex;
          return AppInkWell(
            label: 'кадр ${index + 1} из ${stills.length}',
            selected: current,
            borderRadius: BorderRadius.circular(8),
            onTap: () => onSelected(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              width: itemWidth(compact),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: current
                      ? AppColors.planned
                      : Colors.white.withValues(alpha: 0.18),
                  width: current ? 2.5 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AppImage(
                      url: stills[index],
                      fit: BoxFit.cover,
                      memCacheWidth: 300,
                    ),
                    if (current)
                      Container(
                        color: AppColors.planned.withValues(alpha: 0.18),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
