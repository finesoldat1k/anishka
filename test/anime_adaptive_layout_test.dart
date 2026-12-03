import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/anime_card.dart';
import 'package:anishka/ui/core/widgets/anime_grid.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/anime_skeleton.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/utils/layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _anime = ShikimoriAnime(
  id: 1,
  name: 'a title that takes two lines',
  russian: 'длинное название аниме в несколько строк',
  kind: 'tv',
  score: '8.5',
  status: 'ongoing',
  episodes: 24,
  episodesAired: 12,
  image: const ShikimoriImage(),
  url: '/animes/1',
);
final _release = AnimeRelease.fromShikimoriDetails(_anime.toDetailsPreview());

void main() {
  for (final grid in [true, false]) {
    testWidgets(
      '${grid ? 'grid' : 'list'} respects card sizing and keeps its skeleton aligned',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final library = LibraryStore(await SharedPreferences.getInstance());
        addTearDown(library.dispose);
        addTearDown(tester.view.reset);

        final posterWidths = <double>[];
        for (final width in [320.0, 1280.0]) {
          tester.view.physicalSize = Size(width, 1200);
          tester.view.devicePixelRatio = 1;

          for (final scale in [0.85, 1.2]) {
            final densityScale = scale == 0.85 ? 0.8 : 1.2;

            Widget app({
              required bool loading,
            }) => ChangeNotifierProvider<LibraryStore>.value(
              value: library,
              child: MaterialApp(
                theme: buildAppTheme(
                  iconScale: scale,
                  cardScale: scale,
                  densityScale: densityScale,
                ),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(disableAnimations: true),
                  child: child!,
                ),
                home: Scaffold(
                  body: Column(
                    children: [
                      SizedBox(
                        height: 48,
                        child: const Center(
                          child: AppIcon(AppIcons.house, size: 20),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: kMaxContentWidth,
                            ),
                            child: CustomScrollView(
                              slivers: [
                                SliverPadding(
                                  padding: EdgeInsets.all(
                                    pagePadding(
                                      width.clamp(0, kMaxContentWidth),
                                    ),
                                  ),
                                  sliver: loading
                                      ? grid
                                            ? const SliverAnimeGridSkeleton()
                                            : const SliverAnimeListSkeleton()
                                      : grid
                                      ? SliverAnimeGrid(
                                          items: [_release],
                                          onTap: (_) {},
                                        )
                                      : SliverAnimeList(
                                          items: [_release],
                                          onTap: (_) {},
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );

            await tester.pumpWidget(app(loading: false));
            await tester.pumpAndSettle();

            final renderedIcon = tester.widget<Icon>(
              find.descendant(
                of: find.byType(AppIcon).first,
                matching: find.byType(Icon),
              ),
            );
            expect(renderedIcon.size, closeTo(20 * scale, 0.01));

            final card = grid
                ? find.byType(AnimeCard).first
                : find.byType(AnimeListTile).first;
            final loadedSize = tester.getSize(card);
            final poster = tester.getSize(
              find.descendant(of: card, matching: find.byType(AppImage)).first,
            );
            posterWidths.add(poster.width);

            await tester.pumpWidget(app(loading: true));
            await tester.pumpAndSettle();
            final skeleton = grid
                ? find.byType(AnimeCardSkeleton).first
                : find.byType(AnimeListTileSkeleton).first;
            final skeletonSize = tester.getSize(skeleton);
            expect(skeletonSize.width, closeTo(loadedSize.width, 0.01));
            expect(skeletonSize.height, closeTo(loadedSize.height, 0.01));
            expect(tester.takeException(), isNull);
          }
        }
        expect(posterWidths.last, greaterThan(posterWidths.first));
      },
    );
  }

  for (final grid in [true, false]) {
    testWidgets(
      '${grid ? 'grid' : 'list'} grows on desktop and matches its skeleton',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final library = LibraryStore(await SharedPreferences.getInstance());
        library.setStatus(
          AnimeRelease.fromShikimoriDetails(_anime.toDetailsPreview()),
          CollectionStatus.watching,
        );
        addTearDown(library.dispose);
        addTearDown(tester.view.reset);
        double? mobilePosterWidth;
        double? mobileFontSize;
        for (final width in [320.0, 600.0, 900.0, 1440.0, 2560.0, 3840.0]) {
          tester.view.physicalSize = Size(width, 1200);
          tester.view.devicePixelRatio = 1;
          for (final scale in [1.0, 1.8]) {
            Widget app({required bool loading}) =>
                ChangeNotifierProvider<LibraryStore>.value(
                  value: library,
                  child: MaterialApp(
                    theme: buildAppTheme(),
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(scale),
                        disableAnimations: true,
                      ),
                      child: child!,
                    ),
                    home: Scaffold(
                      body: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: kMaxContentWidth,
                          ),
                          child: CustomScrollView(
                            slivers: [
                              SliverPadding(
                                padding: EdgeInsets.all(
                                  pagePadding(width.clamp(0, kMaxContentWidth)),
                                ),
                                sliver: loading
                                    ? grid
                                          ? const SliverAnimeGridSkeleton()
                                          : const SliverAnimeListSkeleton()
                                    : grid
                                    ? SliverAnimeGrid(
                                        items: [_release, _release],
                                        onTap: (_) {},
                                      )
                                    : SliverAnimeList(
                                        items: [_release, _release],
                                        onTap: (_) {},
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
            await tester.pumpWidget(app(loading: false));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$width / $scale');
            expect(find.text('смотрю'), findsNWidgets(2));
            final card = grid
                ? find.byType(AnimeCard).first
                : find.byType(AnimeListTile).first;
            final loadedSize = tester.getSize(card);
            final poster = tester.getSize(
              find.descendant(of: card, matching: find.byType(AppImage)).first,
            );
            final title = tester.widget<Text>(
              find
                  .descendant(
                    of: card,
                    matching: find.text(_anime.displayTitle),
                  )
                  .first,
            );
            if (width == 320 && scale == 1) {
              mobilePosterWidth = poster.width;
              mobileFontSize = title.style!.fontSize;
              if (!grid) expect(poster.width, 58);
            }
            if (width >= 1440 && scale == 1) {
              expect(poster.width, greaterThan(mobilePosterWidth! * 1.4));
              expect(title.style!.fontSize, greaterThan(mobileFontSize!));
            }
            expect(poster.width / poster.height, closeTo(2 / 3, 0.01));
            await tester.pumpWidget(app(loading: true));
            await tester.pumpAndSettle();
            final skeleton = grid
                ? find.byType(AnimeCardSkeleton).first
                : find.byType(AnimeListTileSkeleton).first;
            final skeletonSize = tester.getSize(skeleton);
            expect(skeletonSize.width, closeTo(loadedSize.width, 0.01));
            expect(
              skeletonSize.height,
              closeTo(loadedSize.height, 0.01),
              reason: '$width / $scale',
            );
            expect(tester.takeException(), isNull, reason: '$width / $scale');
          }
        }
      },
    );
  }
}
