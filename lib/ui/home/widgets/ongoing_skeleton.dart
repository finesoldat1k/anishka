import 'package:anishka/ui/core/widgets/anime_grid.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:material_ui/material_ui.dart';

class OngoingSkeleton extends StatelessWidget {
  const OngoingSkeleton({super.key, required this.grid});
  final bool grid;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return SkeletonRegion(
          child: CustomScrollView(
            physics: const NeverScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 18),
                  child: SectionHeaderSkeleton(compact: compact),
                ),
              ),
              if (grid)
                const SliverAnimeGridSkeleton()
              else
                const SliverAnimeListSkeleton(),
            ],
          ),
        );
      },
    );
  }
}
