import 'package:material_ui/material_ui.dart';

import '../../../core/storage/library_store.dart';
import '../home_tab.dart';
import 'library_view.dart';
import 'ongoing_view.dart';

class HomeContent extends StatelessWidget {
  const HomeContent({
    super.key,
    required this.tab,
    required this.grid,
    required this.library,
    required this.onOpen,
    required this.onBrowse,
  });

  final HomeTab tab;
  final bool grid;
  final LibraryStore library;
  final ValueChanged<Object> onOpen;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => switch (tab) {
    HomeTab.airing => OngoingView(
      key: const ValueKey('airing'),
      onOpen: onOpen,
      grid: grid,
    ),
    HomeTab.favorites => LibraryView(
      key: const ValueKey('favorites'),
      tab: HomeTab.favorites,
      entries: library.favorites(),
      onOpen: onOpen,
      onBrowse: onBrowse,
      grid: grid,
    ),
    HomeTab.watching => LibraryView(
      key: const ValueKey('watching'),
      tab: HomeTab.watching,
      entries: library.byStatus(CollectionStatus.watching),
      onOpen: onOpen,
      onBrowse: onBrowse,
      grid: grid,
    ),
    HomeTab.planned => LibraryView(
      key: const ValueKey('planned'),
      tab: HomeTab.planned,
      entries: library.byStatus(CollectionStatus.planned),
      onOpen: onOpen,
      onBrowse: onBrowse,
      grid: grid,
    ),
    HomeTab.completed => LibraryView(
      key: const ValueKey('completed'),
      tab: HomeTab.completed,
      entries: library.byStatus(CollectionStatus.completed),
      onOpen: onOpen,
      onBrowse: onBrowse,
      grid: grid,
    ),
  };
}
