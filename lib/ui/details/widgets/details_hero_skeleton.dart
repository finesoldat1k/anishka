import 'dart:math' as math;

import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';

class DetailsHeroSkeleton extends StatelessWidget {
  const DetailsHeroSkeleton({
    super.key,
    required this.compact,
    required this.padding,
  });

  final bool compact;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SkeletonLine(fraction: 0.28, height: 9),
        const SizedBox(height: 12),
        SkeletonLine(fraction: 0.92, height: (compact ? 24 : 40) * scale),
        const SizedBox(height: 8),
        SkeletonLine(fraction: 0.66, height: (compact ? 24 : 40) * scale),
        const SizedBox(height: 12),
        const SkeletonLine(fraction: 0.45, height: 11),
        const SizedBox(height: 14),
        const SkeletonLine(fraction: 0.7, height: 11),
      ],
    );
    final actionHeight = math.max(
      49.0,
      MediaQuery.textScalerOf(context).scale(13) * 1.55 + 24,
    );
    Widget action({double? width}) =>
        SkeletonBox(width: width, height: actionHeight, borderRadius: 14);
    final actions = LayoutBuilder(
      builder: (context, constraints) {
        if (!compact) {
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              action(width: 170 * scale),
              action(width: 140 * scale),
              action(width: 152 * scale),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            action(),
            const SizedBox(height: 9),
            if (constraints.maxWidth >= 320 * scale)
              Row(
                children: [
                  Expanded(child: action()),
                  const SizedBox(width: 9),
                  Expanded(child: action()),
                ],
              )
            else ...[
              action(),
              const SizedBox(height: 9),
              action(),
            ],
          ],
        );
      },
    );

    return ColoredBox(
      color: AppColors.backgroundLift,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 1280,
            minHeight: compact ? 0 : 480,
          ),
          child: Padding(
            padding: pageInsets(
              context,
              horizontal: padding,
              top: MediaQuery.paddingOf(context).top + (compact ? 78 : 104),
              bottom: compact ? 32 : 48,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(
                      width: compact ? 96 : 196,
                      height: compact ? 144 : 294,
                      borderRadius: 14,
                    ),
                    SizedBox(width: compact ? 16 : 28),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading,
                          if (!compact) ...[
                            const SizedBox(height: 24),
                            actions,
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (compact) ...[const SizedBox(height: 22), actions],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
