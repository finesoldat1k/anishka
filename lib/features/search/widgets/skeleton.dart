import 'package:material_ui/material_ui.dart';

import '../../../ui/widgets/anime_grid.dart';
import '../../../ui/widgets/anime_list_tile.dart';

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
