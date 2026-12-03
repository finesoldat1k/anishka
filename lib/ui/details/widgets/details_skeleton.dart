import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/details/widgets/details_body_skeleton.dart';
import 'package:anishka/ui/details/widgets/details_hero_skeleton.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';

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
