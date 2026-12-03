import 'package:anishka/ui/core/widgets/anime_grid.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:material_ui/material_ui.dart';

class SearchGridSkeleton extends StatelessWidget {
  const SearchGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const CustomScrollView(
      physics: NeverScrollableScrollPhysics(),
      slivers: [SliverAnimeGridSkeleton()],
    );
  }
}

class SearchListSkeleton extends StatelessWidget {
  const SearchListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const CustomScrollView(
      physics: NeverScrollableScrollPhysics(),
      slivers: [SliverAnimeListSkeleton()],
    );
  }
}
