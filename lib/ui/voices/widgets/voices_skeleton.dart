import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:material_ui/material_ui.dart';

class VoiceTileSkeleton extends StatelessWidget {
  const VoiceTileSkeleton({super.key, required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
    child: Row(
      children: [
        const SkeletonBox(width: 44, height: 44, borderRadius: 13),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonLine(fraction: .47, height: 14),
              SizedBox(height: 8),
              SkeletonLine(fraction: .68, height: 10),
            ],
          ),
        ),
        if (!compact) ...[
          const SkeletonBox(width: 76, height: 12),
          const SizedBox(width: 32),
          const SkeletonBox(width: 16, height: 16),
        ],
      ],
    ),
  );
}

class TranslationFiltersSkeleton extends StatelessWidget {
  const TranslationFiltersSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const SkeletonRegion(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: SkeletonBox(height: 48, borderRadius: 14)),
            SizedBox(width: 12),
            SkeletonBox(width: 124, height: 48, borderRadius: 14),
          ],
        ),
        SizedBox(height: 18),
      ],
    ),
  );
}
