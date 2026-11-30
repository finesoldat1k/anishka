import 'package:anishka/core/theme/app_theme.dart';
import 'package:anishka/features/details/widgets/details_skeleton.dart';
import 'package:anishka/ui/widgets/anime_card.dart';
import 'package:anishka/ui/widgets/anime_list_tile.dart';
import 'package:anishka/ui/widgets/skeleton.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final viewport in [
    (size: const Size(320, 640), scale: 1.0),
    (size: const Size(390, 844), scale: 1.8),
    (size: const Size(2560, 1440), scale: 1.0),
    (size: const Size(3840, 2160), scale: 1.25),
  ]) {
    for (final grid in [true, false]) {
      testWidgets('loading ${grid ? 'grid' : 'list'} fills ${viewport.size}', (
        tester,
      ) async {
        tester.view.physicalSize = viewport.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(viewport.scale)),
              child: child!,
            ),
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  const SliverToBoxAdapter(child: SizedBox(height: 96)),
                  if (grid)
                    const SliverAnimeGridSkeleton()
                  else
                    const SliverAnimeListSkeleton(),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        final cards = grid
            ? find.byType(AnimeCardSkeleton)
            : find.byType(SkeletonRow);
        final bottom = List.generate(
          cards.evaluate().length,
          (index) => tester.getBottomRight(cards.at(index)).dy,
        ).reduce((a, b) => a > b ? a : b);
        expect(
          bottom,
          greaterThanOrEqualTo(viewport.size.height - (grid ? 0 : 10)),
          reason: 'only the normal row spacing may remain at the lower edge',
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('details loading sections fit ${viewport.size}', (
      tester,
    ) async {
      tester.view.physicalSize = viewport.size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(viewport.scale)),
            child: child!,
          ),
          home: const Scaffold(body: DetailsSkeleton()),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(SkeletonRail), findsNWidgets(2));
    });
  }

  testWidgets('reduced motion leaves no loading ticker running', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const Scaffold(
          body: SkeletonRegion(
            child: Column(
              children: [SkeletonBox(height: 20), SkeletonBox(height: 20)],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });
}
