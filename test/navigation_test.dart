import 'dart:async';

import 'package:anishka/app/anishka_app.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/anime_card.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/episode_card.dart';
import 'package:anishka/ui/core/widgets/gradient_button.dart';
import 'package:anishka/ui/details/details_screen.dart';
import 'package:anishka/ui/details/widgets/stills_viewer.dart';
import 'package:anishka/ui/episodes/episodes_screen.dart';
import 'package:anishka/ui/home/home_screen.dart';
import 'package:anishka/ui/home/widgets/library_view.dart';
import 'package:anishka/ui/home/widgets/ongoing_view.dart';
import 'package:anishka/ui/player/player_screen.dart';
import 'package:anishka/ui/search/search_screen.dart';
import 'package:anishka/ui/voices/voiceover_screen.dart';
import 'package:anishka/utils/keyboard.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final push in [false, true]) {
    testWidgets(
      'holiday decorations follow the preference and pause for playback, push=$push',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: true);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        final settings = tester
            .widget<AnishkaApp>(find.byType(AnishkaApp))
            .settings;
        final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
        final snow = find.byKey(const ValueKey('holiday-snow'));
        expect(snow, findsNothing);
        settings.setHolidayDecorations(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(snow, findsOneWidget);

        final source = AnimeSource(
          id: 'test',
          shikimoriAnime: _items.first.toDetailsPreview(),
          release: AnimeRelease.fromJson({
            'id': 42,
            'episodes': [
              {
                'id': 'episode-1',
                'ordinal': 1,
                'resolver_source': 'test',
                'resolver_id': '1',
              },
            ],
          }),
          voiceover: const GenericVoiceover(
            id: 'test',
            title: 'тест',
            subtitle: '',
            source: 'test',
          ),
          sourceType: 'test',
        );
        fixture.repository.playbackSource = source;
        if (push) {
          unawaited(router.push('/watch/42/1', extra: source));
        } else {
          router.go('/watch/42/1', extra: source);
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump();
        expect(find.byType(PlayerScreen), findsOneWidget);
        expect(snow, findsNothing);

        if (push) {
          router.pop();
        } else {
          router.go('/');
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(snow, findsOneWidget);
        settings.setHolidayDecorations(false);
        await tester.pumpAndSettle();
        expect(snow, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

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
        Colors.white,
      );
      expect((decoration.shape as RoundedRectangleBorder).side.width, 3);
      expect(decoration.shadows, isNotEmpty);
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
    expect(find.byType(StillsViewer), findsOneWidget);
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

  testWidgets('Escape clears focus before back and home exit confirmation', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('хочешь выйти?'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('хочешь выйти?'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('хочешь выйти?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('хочешь выйти?'), findsNothing);
  });

  testWidgets('wheel in the side gutter scrolls the home catalog', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final catalog = find.descendant(
      of: find.byType(OngoingView),
      matching: find.byType(CustomScrollView),
    );
    final position = _position(tester, catalog);
    expect(position.pixels, 0);

    await tester.sendEventToBinding(
      const PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: Offset(10, 430),
        scrollDelta: Offset(0, 240),
      ),
    );
    await tester.pump();
    expect(position.pixels, greaterThan(0));
  });

  for (final recovering in [false, true]) {
    for (final exit in ['Escape', 'back button', 'system back']) {
      testWidgets(
        'interface remains usable after leaving player via $exit, recovering=$recovering',
        (tester) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          final highlightStrategy = FocusManager.instance.highlightStrategy;
          FocusManager.instance.highlightStrategy =
              FocusHighlightStrategy.alwaysTraditional;
          addTearDown(
            () => FocusManager.instance.highlightStrategy = highlightStrategy,
          );
          final fixture = await _Fixture.create(tester, grid: true);
          if (recovering) fixture.repository.stream.complete(null);
          await tester.pumpWidget(fixture.app);
          await tester.pumpAndSettle();
          final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
          await tester.tap(find.byType(AnimeCard).hitTestable().first);
          await tester.pumpAndSettle();

          final anime = _items.first.toDetailsPreview();
          final release = AnimeRelease.fromJson({
            'id': 42,
            'name': {'main': anime.displayTitle},
            'shikimori': {'id': anime.id},
            'episodes': [
              for (var ordinal = 1; ordinal <= 80; ordinal++)
                {
                  'id': 'episode-$ordinal',
                  'ordinal': ordinal,
                  'duration': 1440,
                  'resolver_source': 'test',
                  'resolver_id': '$ordinal',
                },
            ],
          });
          const voice = GenericVoiceover(
            id: 'test:озвучка / dub',
            title: 'тестовая озвучка',
            subtitle: 'тест',
            source: 'test',
          );
          unawaited(
            router.push<void>(
              '/watch/42/64',
              extra: AnimeSource(
                id: 'test',
                shikimoriAnime: anime,
                release: release,
                voiceover: voice,
                sourceType: 'test',
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.byType(PlayerScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (recovering) {
            expect(find.text('восстанавливаем видео'), findsOneWidget);
          }
          await tester.tap(find.byTooltip('следующая серия'));
          await tester.pump();

          await _navigateBack(tester, exit);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(tester.takeException(), isNull);
          await tester.pumpAndSettle();
          expect(find.byType(PlayerScreen), findsNothing);
          expect(find.byType(EpisodesScreen), findsOneWidget);
          expect(
            router.state.uri.path,
            '/anime/shikimori/${anime.id}/voices/'
            '${Uri.encodeComponent(voice.id)}/episodes',
          );
          expect(router.state.uri.queryParameters['episode'], '65');
          final current = find.byWidgetPredicate(
            (widget) => widget is EpisodeCard && widget.current,
          );
          expect(current, findsOneWidget);
          expect(tester.widget<EpisodeCard>(current).episode.ordinal, 65);
          expect(current.hitTestable(), findsOneWidget);
          expect(tester.getCenter(current).dy, closeTo(450, 1));
          expect(fixture.library.progressFor(42)?.episode, 65);
          expect(fixture.library.progressFor(42)?.voice, voice.id);
          if (!recovering) {
            fixture.repository.stream.complete(null);
            await tester.pump();
          }

          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(hasKeyboardNavigationFocus, isTrue);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pump();
          expect(hasKeyboardNavigationFocus, isFalse);
          expect(find.byType(EpisodesScreen), findsOneWidget);
          await tester.tap(current, kind: PointerDeviceKind.mouse);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.byType(PlayerScreen), findsOneWidget);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.byType(EpisodesScreen), findsOneWidget);
          expect(current.hitTestable(), findsOneWidget);

          await _navigateBack(tester, exit);
          await tester.pumpAndSettle();
          expect(find.byType(VoiceoverScreen), findsOneWidget);
          expect(router.state.uri.path, '/anime/shikimori/${anime.id}/voices');
          await _navigateBack(tester, exit);
          await tester.pumpAndSettle();
          expect(find.byType(DetailsScreen), findsOneWidget);
          expect(
            tester
                .widget<DetailsScreen>(find.byType(DetailsScreen))
                .shikimoriId,
            anime.id,
          );
          expect(router.state.uri.path, '/anime/shikimori/${anime.id}');
          final favorite = find.widgetWithText(GradientButton, 'в избранном');
          await tester.ensureVisible(favorite);
          await tester.tap(favorite);
          await tester.pumpAndSettle();
          expect(
            find.widgetWithText(GradientButton, 'в избранное'),
            findsOneWidget,
          );

          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expect(hasKeyboardNavigationFocus, isTrue);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pump();
          expect(hasKeyboardNavigationFocus, isFalse);
          await tester.tap(find.byTooltip('назад'));
          await tester.pumpAndSettle();
          expect(find.byType(HomeScreen), findsOneWidget);
          await tester.tap(find.byTooltip('открыть поиск'));
          await tester.pumpAndSettle();
          expect(find.byType(SearchScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('direct player link returns to its voice and a late episode', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    final anime = _items.first.toDetailsPreview();
    const voice = AniLibriaVoiceover(releaseId: 42, members: []);
    final release = AnimeRelease.fromJson({
      'id': 42,
      'shikimori': {'id': anime.id},
      'episodes': [
        for (var index = 1; index <= 100; index++)
          {
            'id': 'episode-$index',
            'ordinal': index * 2,
            'resolver_source': 'test',
            'resolver_id': '$index',
          },
      ],
    });
    fixture.repository.playbackSource = AnimeSource(
      id: 'test',
      shikimoriAnime: anime,
      release: release,
      voiceover: voice,
      sourceType: 'test',
    );
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    router.go('/watch/42/148?voice=${Uri.encodeComponent(voice.id)}');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(router.canPop(), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);
    expect(find.byType(EpisodesScreen), findsOneWidget);
    expect(
      tester.widget<EpisodesScreen>(find.byType(EpisodesScreen)).voiceId,
      voice.id,
    );
    expect(find.text('хочешь выйти?'), findsNothing);
    final current = find.byWidgetPredicate(
      (widget) => widget is EpisodeCard && widget.current,
    );
    expect(tester.widget<EpisodeCard>(current).episode.ordinal, 148);
    expect(current.hitTestable(), findsOneWidget);
    expect(tester.getCenter(current).dy, closeTo(450, 1));
    await _navigateBack(tester, 'system back');
    await tester.pumpAndSettle();
    expect(find.byType(VoiceoverScreen), findsOneWidget);
    expect(router.state.uri.path, '/anime/shikimori/${anime.id}/voices');
    await _navigateBack(tester, 'system back');
    await tester.pumpAndSettle();
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(router.state.uri.path, '/anime/shikimori/${anime.id}');
    expect(tester.takeException(), isNull);
  });

  testWidgets('playback back chain retains all voices and the anime page', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    final anime = _items.first.toDetailsPreview();
    final release = AnimeRelease.fromJson({
      'id': 42,
      'name': {'main': anime.displayTitle},
      'shikimori': {'id': anime.id},
      'episodes': [
        {
          'id': 'episode-1',
          'ordinal': 1,
          'resolver_source': 'test',
          'resolver_id': '1',
        },
      ],
    });
    final sources = [
      for (final title in ['первая студия', 'вторая студия'])
        AnimeSource(
          id: title,
          shikimoriAnime: anime,
          release: release,
          voiceover: GenericVoiceover(
            id: title,
            title: title,
            subtitle: 'тест',
            source: 'test',
          ),
          sourceType: 'test',
        ),
    ];
    fixture.repository.playbackSource = sources.first;
    fixture.repository.additionalSources = [sources.last];
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    await tester.tap(find.byType(AnimeCard).hitTestable().first);
    await tester.pumpAndSettle();
    final play = find.widgetWithText(GradientButton, 'воспроизвести');
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(find.byType(VoiceoverScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('source-library-header-test')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppInkWell, 'первая студия'));
    await tester.pumpAndSettle();
    expect(find.byType(EpisodesScreen), findsOneWidget);
    await tester.tap(find.byType(EpisodeCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(PlayerScreen), findsOneWidget);

    await _navigateBack(tester, 'back button');
    await tester.pumpAndSettle();
    expect(find.byType(EpisodesScreen), findsOneWidget);
    await _navigateBack(tester, 'back button');
    await tester.pumpAndSettle();
    expect(find.byType(VoiceoverScreen), findsOneWidget);
    expect(find.text('первая студия'), findsOneWidget);
    expect(find.text('вторая студия'), findsOneWidget);
    await _navigateBack(tester, 'back button');
    await tester.pumpAndSettle();
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(router.state.uri.path, '/anime/shikimori/${anime.id}');
    await _navigateBack(tester, 'back button');
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalog fills a tall window without a preliminary scroll', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    tester.view.physicalSize = const Size(1280, 6000);
    fixture.repository.catalogPage = (page, limit) async =>
        page == 1 ? _items.take(limit).toList() : [_items[30]];
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    expect(fixture.repository.catalogPages, [1, 2]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalog retries the failed page without clearing loaded anime', (
    tester,
  ) async {
    final fixture = await _Fixture.create(tester, grid: true);
    var failed = false;
    fixture.repository.catalogPage = (page, limit) async {
      if (page == 1) return _items.take(limit).toList();
      if (!failed) {
        failed = true;
        throw StateError('offline');
      }
      return _items.skip(30).take(2).toList();
    };
    await tester.pumpWidget(fixture.app);
    await tester.pumpAndSettle();
    final catalog = find.descendant(
      of: find.byType(OngoingView),
      matching: find.byType(CustomScrollView),
    );
    final position = _position(tester, catalog);
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(fixture.repository.catalogPages, [1, 2]);
    final retry = find.byKey(const ValueKey('catalog-load-more-retry'));
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    expect(retry.hitTestable(), findsOneWidget);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(fixture.repository.catalogPages, [1, 2, 2]);
    expect(retry, findsNothing);
    position.jumpTo(position.minScrollExtent);
    await tester.pumpAndSettle();
    expect(find.textContaining('32 релиза'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final grid in [true, false]) {
    testWidgets('catalog loads successive pages on scroll, grid=$grid', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final fixture = await _Fixture.create(tester, grid: grid);
      fixture.repository.catalogPage = (page, limit) async => page <= 4
          ? List.generate(
              limit,
              (index) => ShikimoriAnime.fromJson({
                'id': (page - 1) * limit + index + 1,
                'name': 'anime ${(page - 1) * limit + index + 1}',
              }),
            )
          : [];
      await tester.pumpWidget(fixture.app);
      await tester.pumpAndSettle();
      final catalog = find.descendant(
        of: find.byType(OngoingView),
        matching: find.byType(CustomScrollView),
      );
      for (var page = 2; page <= 5; page++) {
        _position(
          tester,
          catalog,
        ).jumpTo(_position(tester, catalog).maxScrollExtent);
        await tester.pumpAndSettle();
        expect(fixture.repository.catalogPages.last, page);
      }
      _position(
        tester,
        catalog,
      ).jumpTo(_position(tester, catalog).maxScrollExtent);
      await tester.pumpAndSettle();
      expect(fixture.repository.catalogPages, [1, 2, 3, 4, 5]);
      expect(
        fixture.repository.catalogStatuses.every((status) => status == null),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'search applies and resets filters without a title, grid=$grid',
      (tester) async {
        final fixture = await _Fixture.create(tester, grid: grid);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('открыть поиск'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('search-filters-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('search-filter-kind')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('фильм').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('search-filters-apply')));
        await tester.pumpAndSettle();

        expect(fixture.repository.searchRequests.last, (
          '',
          const AnimeSearchFilters(kind: 'movie'),
        ));
        expect(find.textContaining('по фильтрам'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SearchScreen),
            matching: find.byType(CustomScrollView),
          ),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('search-filters-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('search-filters-reset')));
        await tester.tap(find.byKey(const ValueKey('search-filters-apply')));
        await tester.pumpAndSettle();
        expect(fixture.repository.searchRequests, hasLength(1));
        expect(find.text('поиск по каталогу'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'home and search scrollbars drag before wheel input, grid=$grid',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final fixture = await _Fixture.create(tester, grid: grid);
        await tester.pumpWidget(fixture.app);
        await tester.pumpAndSettle();

        final catalog = find.descendant(
          of: find.byType(OngoingView),
          matching: find.byType(CustomScrollView),
        );
        await _dragInitialPageThumb(tester, catalog);

        await tester.tap(find.text('избранное'));
        await tester.pumpAndSettle();
        final library = find.descendant(
          of: find.byType(LibraryView),
          matching: find.byType(CustomScrollView),
        );
        await _dragInitialPageThumb(tester, library);

        await tester.tap(find.byTooltip('открыть поиск'));
        await tester.pumpAndSettle();
        for (final query in ['первый', 'второй']) {
          await tester.enterText(find.byType(TextField), query);
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pumpAndSettle();
          final results = find.descendant(
            of: find.byType(SearchScreen),
            matching: find.byType(CustomScrollView),
          );
          await _dragInitialPageThumb(tester, results);
        }
        expect(tester.takeException(), isNull);
      },
    );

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
        await tester.tap(find.text('каталог'));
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

Future<void> _dragInitialPageThumb(
  WidgetTester tester,
  Finder scrollView,
) async {
  final position = _position(tester, scrollView);
  expect(position.pixels, 0);
  expect(position.maxScrollExtent, greaterThan(0));
  final thumb = find
      .byKey(const ValueKey('page-scrollbar-thumb'))
      .hitTestable();
  await tester.dragFrom(
    tester.getCenter(thumb),
    const Offset(0, 80),
    kind: PointerDeviceKind.mouse,
  );
  await tester.pumpAndSettle();
  expect(position.pixels, greaterThan(0));
}

Future<void> _navigateBack(WidgetTester tester, String action) async {
  switch (action) {
    case 'Escape':
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    case 'back button':
      await tester.tap(find.byTooltip('назад'), kind: PointerDeviceKind.mouse);
    case 'system back':
      await tester.binding.handlePopRoute();
  }
}

ScrollPosition _position(WidgetTester tester, Finder scrollView) => tester
    .state<ScrollableState>(
      find.descendant(of: scrollView, matching: find.byType(Scrollable)).first,
    )
    .position;

class _Fixture {
  _Fixture(this.app, this.library, this.repository);
  final Widget app;
  final LibraryStore library;
  final _Repository repository;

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
      ..setHolidayDecorations(false)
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
      library,
      services._repository,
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

  // Render player controls without initializing native video or using the network.
  final stream = Completer<ResolvedStream?>();
  AnimeSource? playbackSource;
  List<AnimeSource> additionalSources = [];
  Future<List<ShikimoriAnime>> Function(int page, int limit)? catalogPage;
  final catalogPages = <int>[];
  final catalogStatuses = <String?>[];
  final searchRequests = <(String, AnimeSearchFilters)>[];

  @override
  Future<AnimeRelease> release(int id, {bool refresh = false}) async =>
      playbackSource!.release;

  @override
  Future<ResolvedStream?> resolveStreamDetailed(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) => stream.future;

  @override
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
  }) async {
    catalogPages.add(page);
    catalogStatuses.add(status);
    return catalogPage?.call(page, limit) ?? (page == 1 ? _items : []);
  }

  @override
  Future<List<ShikimoriAnime>> searchShikimori(
    String query, {
    bool refresh = false,
    AnimeSearchFilters filters = const AnimeSearchFilters(),
  }) async {
    searchRequests.add((query, filters));
    return _items;
  }

  @override
  Future<List<AnimeGenre>> getSearchGenres() async => const [
    AnimeGenre(id: 1, name: 'экшен'),
    AnimeGenre(id: 4, name: 'комедия'),
  ];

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
    sources: [
      if (playbackSource case final source? when source.shikimoriAnime.id == id)
        source,
      ...additionalSources.where((source) => source.shikimoriAnime.id == id),
    ],
    related: const [],
  );
}
