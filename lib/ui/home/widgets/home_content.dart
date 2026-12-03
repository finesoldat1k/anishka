import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/home/models/home_tab.dart';
import 'package:anishka/ui/home/widgets/library_view.dart';
import 'package:anishka/ui/home/widgets/ongoing_view.dart';
import 'package:material_ui/material_ui.dart';

class HomeContent extends StatelessWidget {
  const HomeContent({
    super.key,
    required this.tab,
    required this.grid,
    required this.entries,
    required this.onOpen,
    required this.onBrowse,
  });

  final HomeTab tab;
  final bool grid;
  final List<LibraryEntry> entries;
  final ValueChanged<Object> onOpen;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => switch (tab) {
    HomeTab.airing => OngoingView(
      key: const ValueKey('airing'),
      onOpen: onOpen,
      grid: grid,
    ),
    _ => LibraryView(
      key: ValueKey(tab.name),
      tab: tab,
      entries: entries,
      onOpen: onOpen,
      onBrowse: onBrowse,
      grid: grid,
    ),
  };
}
