import 'package:anishka/app.dart';
import 'package:anishka/core/api/service_registry.dart';
import 'package:anishka/core/cache/unified_cache.dart';
import 'package:anishka/core/models/anime_release.dart';
import 'package:anishka/core/models/anime_source.dart';
import 'package:anishka/core/models/shikimori_anime.dart';
import 'package:anishka/core/repository/unified_repository.dart';
import 'package:anishka/core/services/app_services.dart';
import 'package:anishka/core/storage/app_settings_store.dart';
import 'package:anishka/core/storage/library_store.dart';
import 'package:anishka/core/storage/playback_settings_store.dart';
import 'package:anishka/core/storage/search_store.dart';
import 'package:anishka/core/theme/app_colors.dart';
import 'package:anishka/core/theme/app_theme.dart';
import 'package:anishka/core/utils/keyboard.dart';
import 'package:anishka/features/details/details_screen.dart';
import 'package:anishka/features/details/widgets/stills_viewer.dart';
import 'package:anishka/features/home/home_screen.dart';
import 'package:anishka/features/home/widgets/library_view.dart';
import 'package:anishka/features/home/widgets/ongoing_view.dart';
import 'package:anishka/features/search/search_screen.dart';
import 'package:anishka/ui/widgets/anime_card.dart';
import 'package:anishka/ui/widgets/anime_list_tile.dart';
import 'package:anishka/ui/widgets/app_back_button.dart';
import 'package:anishka/ui/widgets/app_ink_well.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'actions have one tab stop, a visible ring and native activation',
    (tester) async {
      final activated = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Column(
              children: [
                for (final label in ['first', 'second'])
                  AppInkWell(
                    onTap: () => activated.add(label),
                    child: Text(label),
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final first = find.widgetWithText(AppInkWell, 'first');
      final decoration =
          tester
                  .widget<Container>(
                    find
                        .descendant(of: first, matching: find.byType(Container))
                        .first,
                  )
                  .foregroundDecoration!
              as ShapeDecoration;
      expect(
        (decoration.shape as RoundedRectangleBorder).side.color,
        AppColors.accentBright,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(activated, ['first']);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(activated, ['first', 'second']);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(activated, ['first', 'second', 'first']);
    },
  );

  testWidgets('back precedes page content in keyboard traversal', (
    tester,
  ) async {
    final activated = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: AppBackScope(
            onBack: () => activated.add('back'),
            child: Center(
              child: AppInkWell(
                onTap: () => activated.add('content'),
                child: const Text('content'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(activated, ['back']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(activated, ['back', 'content']);
  });

  testWidgets('viewer supports arrows, boundaries, thumbnails and Escape', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StillsViewer(
                    stills: List.filled(40, ''),
                    initialIndex: 22,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('23 / 40'), findsOneWidget);
    final rail = tester.widget<ListView>(find.byType(ListView));
    expect(rail.controller!.offset, greaterThan(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('24 / 40'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('23 / 40'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('40 / 40'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('1 / 40'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(StillsViewer), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text editing and modified shortcuts are detected', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TextField(focusNode: focus)),
      ),
    );
    focus.requestFocus();
    await tester.pump();
    expect(isEditingText, isTrue);
    await tester.enterText(find.byType(TextField), 'm f k n поиск');
    expect(find.text('m f k n поиск'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    expect(hasShortcutModifier, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(hasShortcutModifier, isFalse);
    focus.unfocus();
    await tester.pump();
    expect(isEditingText, isFalse);
  });

  for (final grid in [true, false]) {
    testWidgets(
      'catalog and library retain scroll after navigation, grid=$grid',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: grid);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        final catalog = find.descendant(
          of: find.byType(OngoingView),
          matching: find.byType(CustomScrollView),
        );
        await tester.drag(catalog, const Offset(0, -900));
        await tester.pumpAndSettle();
        final position = _position(tester, catalog);
        final offset = position.pixels;
        expect(offset, greaterThan(0));
        final card = grid ? find.byType(AnimeCard) : find.byType(AnimeListTile);
        await tester.tap(card.hitTestable().first);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsScreen), findsOneWidget);
        await tester.tap(find.byTooltip('назад'));
        await tester.pumpAndSettle();
        expect(_position(tester, catalog).pixels, closeTo(offset, 1));

        await tester.tap(find.text('избранное'));
        await tester.pumpAndSettle();
        final library = find.descendant(
          of: find.byType(LibraryView),
          matching: find.byType(CustomScrollView),
        );
        await tester.drag(library, const Offset(0, -700));
        await tester.pumpAndSettle();
        final libraryOffset = _position(tester, library).pixels;
        expect(libraryOffset, greaterThan(0));
        await tester.tap(card.hitTestable().first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('назад'));
        await tester.pumpAndSettle();
        expect(_position(tester, library).pixels, closeTo(libraryOffset, 1));
        await tester.tap(find.text('сейчас'));
        await tester.pumpAndSettle();
        expect(_position(tester, catalog).pixels, closeTo(offset, 1));
        await tester.tap(find.text('избранное'));
        await tester.pumpAndSettle();
        expect(_position(tester, library).pixels, closeTo(libraryOffset, 1));
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'search restores results position and opens new queries at top, grid=$grid',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: grid);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('открыть поиск'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'первый');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        final results = find.descendant(
          of: find.byType(SearchScreen),
          matching: find.byType(CustomScrollView),
        );
        await tester.drag(results, const Offset(0, -900));
        await tester.pumpAndSettle();
        final offset = _position(tester, results).pixels;
        expect(offset, greaterThan(0));
        final card = grid ? find.byType(AnimeCard) : find.byType(AnimeListTile);
        await tester.tap(card.hitTestable().first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('назад'));
        await tester.pumpAndSettle();
        expect(_position(tester, results).pixels, closeTo(offset, 1));
        await tester.enterText(find.byType(TextField), 'второй');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(_position(tester, results).pixels, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

ScrollPosition _position(WidgetTester tester, Finder scrollView) => tester
    .state<ScrollableState>(
      find.descendant(of: scrollView, matching: find.byType(Scrollable)).first,
    )
    .position;

class _Fixture {
  _Fixture(this.app);
  final Widget app;

  static Future<_Fixture> create(
    WidgetTester tester, {
    required bool grid,
  }) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final library = LibraryStore(prefs);
    final settings = AppSettingsStore(prefs)
      ..setViewMode(grid ? AnimeViewMode.grid : AnimeViewMode.list);
    final search = SearchStore(prefs);
    final playback = PlaybackSettingsStore(prefs);
    final services = _Services(prefs);
    for (final anime in _items.take(45)) {
      library.toggleFavorite(
        AnimeRelease.fromShikimoriDetails(anime.toDetailsPreview()),
      );
    }
    addTearDown(library.dispose);
    addTearDown(settings.dispose);
    addTearDown(search.dispose);
    addTearDown(playback.dispose);
    addTearDown(services.dispose);
    return _Fixture(
      AnishkaApp(
        services: services,
        library: library,
        search: search,
        playback: playback,
        settings: settings,
      ),
    );
  }
}

final _items = List.generate(
  60,
  (index) => ShikimoriAnime(
    id: index + 1,
    name: 'anime $index',
    russian: 'аниме $index',
    kind: 'tv',
    score: '8.5',
    status: 'ongoing',
    episodes: 12,
    episodesAired: 6,
    image: const ShikimoriImage(),
    url: '/animes/${index + 1}',
  ),
);

class _Services extends AppServices {
  _Services(SharedPreferences prefs)
    : _repository = _Repository(),
      super(prefs: prefs);
  final _Repository _repository;
  @override
  UnifiedRepository get repository => _repository;
}

class _Repository extends UnifiedRepository {
  _Repository()
    : super(
        registry: ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: const [],
            enabledIds: const {},
          ),
          sources: SourceProviderRegistry.create(
            providers: const [],
            enabledIds: const {},
          ),
        ),
        cache: UnifiedCache(),
      );

  @override
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
  }) async => page == 1 ? _items : [];

  @override
  Future<List<ShikimoriAnime>> searchShikimori(
    String query, {
    bool refresh = false,
  }) async => _items;

  @override
  Future<AnimeWithSources> getAnimeWithSources(
    int id, {
    bool refresh = false,
    String? titleHint,
    void Function(AnimeWithSources partial)? onPartial,
  }) async => AnimeWithSources(
    shikimoriAnime: _items
        .firstWhere((item) => item.id == id)
        .toDetailsPreview(),
    sources: const [],
    related: const [],
  );
}
