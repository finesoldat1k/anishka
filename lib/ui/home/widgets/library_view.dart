import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/anime_grid.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/section_header.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:anishka/ui/home/models/home_tab.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

class LibraryView extends StatelessWidget {
  const LibraryView({
    super.key,
    required this.tab,
    required this.entries,
    required this.onOpen,
    required this.onBrowse,
    required this.grid,
  });

  final HomeTab tab;
  final List<LibraryEntry> entries;
  final void Function(AnimeRelease anime) onOpen;
  final VoidCallback onBrowse;
  final bool grid;

  EmptyState _empty() {
    final (icon, title, message) = switch (tab) {
      HomeTab.favorites => (
        AppIcons.heart,
        'в избранном пока пусто',
        'нажмите на сердце на странице аниме — и оно появится здесь.',
      ),
      HomeTab.watching => (
        AppIcons.eye,
        'вы ничего не смотрите',
        'поставьте закладку «смотрю», чтобы вернуться к сериалу в один клик.',
      ),
      HomeTab.planned => (
        AppIcons.bookmarkSimple,
        'в планах пока пусто',
        'добавляйте сюда то, что хочется посмотреть чуть позже.',
      ),
      HomeTab.completed => (
        AppIcons.checkCircle,
        'просмотренного пока нет',
        'завершённые тайтлы будут храниться здесь.',
      ),
      HomeTab.airing => (
        AppIcons.playCircle,
        'ничего нет',
        'перейдите на главную, чтобы выбрать аниме.',
      ),
    };

    return EmptyState(
      icon: icon,
      title: title,
      message: message,
      actionLabel: 'смотреть онгоинги',
      onAction: onBrowse,
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = entries.map((entry) => entry.anime).toList();
    final count = entries.length;
    return AppWheelScroll(
      child: CustomScrollView(
        key: PageStorageKey('library-${tab.name}-${grid ? 'grid' : 'list'}'),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 18),
              child: SectionHeader(
                title: tab.label,
                subtitle: count == 0
                    ? 'здесь пока пусто'
                    : '${releasesLabel(count)} в вашей библиотеке',
              ),
            ),
          ),
          if (items.isEmpty)
            SliverFillRemaining(hasScrollBody: false, child: _empty())
          else if (grid)
            SliverAnimeGrid(items: items, onTap: onOpen)
          else
            SliverAnimeList(items: items, onTap: onOpen),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }
}
