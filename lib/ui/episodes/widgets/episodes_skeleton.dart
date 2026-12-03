import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:material_ui/material_ui.dart';

class EpisodeCardSkeleton extends StatelessWidget {
  const EpisodeCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: AppColors.surface.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.border),
    ),
    child: const Row(
      children: [
        SkeletonBox(width: 26, height: 20, borderRadius: 6),
        SizedBox(width: 16),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkeletonLine(fraction: 0.64, height: 12),
              SizedBox(height: 8),
              SkeletonLine(fraction: 0.36, height: 9),
            ],
          ),
        ),
        SizedBox(width: 12),
        SkeletonBox(width: 32, height: 32, borderRadius: 16),
      ],
    ),
  );
}
