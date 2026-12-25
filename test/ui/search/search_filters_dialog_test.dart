import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/search/widgets/search_filters_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final size in [
    const Size(360, 640),
    const Size(1280, 900),
    const Size(700, 300),
  ]) {
    testWidgets('search filters fit $size and apply the selected values', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      AnimeSearchFilters? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          scrollBehavior: const AppScrollBehavior(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showDialog<AnimeSearchFilters>(
                    context: context,
                    builder: (_) => SearchFiltersDialog(
                      filters: const AnimeSearchFilters(),
                      loadGenres: () async => const [
                        AnimeGenre(id: 1, name: 'экшен'),
                      ],
                    ),
                  );
                },
                child: const Text('открыть'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('открыть'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final kind = find.byKey(const ValueKey('search-filter-kind'));
      await tester.ensureVisible(kind);
      await tester.tap(kind);
      await tester.pumpAndSettle();
      await tester.tap(find.text('фильм').last);
      await tester.pumpAndSettle();
      final genre = find.byKey(const ValueKey('search-filter-genre'));
      await tester.ensureVisible(genre);
      await tester.tap(genre);
      await tester.pumpAndSettle();
      await tester.tap(find.text('экшен').last);
      await tester.pumpAndSettle();
      final sort = find.byKey(const ValueKey('search-sort-ranked'));
      await tester.ensureVisible(sort);
      await tester.tap(sort);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('search-filters-apply')));
      await tester.pumpAndSettle();
      expect(
        result,
        const AnimeSearchFilters(kind: 'movie', genreId: 1, order: 'ranked'),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
