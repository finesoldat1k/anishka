import 'package:material_ui/material_ui.dart';

import '../../../core/utils/layout.dart';
import '../../../ui/widgets/skeleton.dart';
import 'body_skeleton.dart';
import 'hero_skeleton.dart';

/// Mirrors the poster/title/actions header and every section that arrives later.
class DetailsSkeleton extends StatelessWidget {
  const DetailsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    final padding = pagePadding(width);

    return SkeletonRegion(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DetailsHeroSkeleton(compact: compact, padding: padding),
            DetailsBodySkeleton(compact: compact, padding: padding),
          ],
        ),
      ),
    );
  }
}
