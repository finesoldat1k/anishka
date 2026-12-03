import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:material_ui/material_ui.dart';

/// Language tags and source metadata take up real space in a voice row.
class VoiceTileSkeleton extends StatelessWidget {
  const VoiceTileSkeleton({super.key, required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 13 : 16,
        vertical: compact ? 12 : 14,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          SkeletonBox(
            width: compact ? 46 : 52,
            height: compact ? 46 : 52,
            borderRadius: 14,
          ),
          SizedBox(width: compact ? 13 : 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkeletonLine(
                  fraction: 0.65,
                  height: scaler.scale(compact ? 13.5 : 15),
                ),
                const SizedBox(height: 7),
                SkeletonLine(fraction: 0.46, height: scaler.scale(9)),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    SkeletonBox(
                      width: 72,
                      height: scaler.scale(10) + 8,
                      borderRadius: 8,
                    ),
                    SkeletonBox(
                      width: 58,
                      height: scaler.scale(10) + 8,
                      borderRadius: 8,
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                SkeletonLine(fraction: 0.78, height: scaler.scale(9)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const SkeletonBox(width: 20, height: 20, borderRadius: 10),
        ],
      ),
    );
  }
}

class TranslationFiltersSkeleton extends StatelessWidget {
  const TranslationFiltersSkeleton({super.key});

  @override
  Widget build(BuildContext context) => SkeletonRegion(
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              SkeletonBox(width: 40, height: 40),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SkeletonLine(fraction: 0.55, height: 12),
                    SizedBox(height: 7),
                    SkeletonLine(fraction: 0.4, height: 10),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              Widget group() => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SkeletonLine(fraction: 0.3, height: 10),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: const [
                      SkeletonBox(width: 52, height: 40),
                      SkeletonBox(width: 78, height: 40),
                      SkeletonBox(width: 84, height: 40),
                    ],
                  ),
                ],
              );
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              if (constraints.maxWidth >= 740 * scale) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: group()),
                    const SizedBox(width: 24),
                    Expanded(child: group()),
                  ],
                );
              }
              return Column(
                children: [group(), const SizedBox(height: 16), group()],
              );
            },
          ),
        ],
      ),
    ),
  );
}
