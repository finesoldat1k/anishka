import 'package:anishka/data/api/sources/source_provider.dart';
import 'package:anishka/data/api/sources/unified_source.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/episode_card.dart';
import 'package:anishka/ui/episodes/episodes_screen.dart';
import 'package:anishka/ui/voices/voiceover_screen.dart';
import 'package:anishka/ui/voices/widgets/voice_option_tile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/anime_fixtures.dart';

void main() {
  testWidgets(
    'voiceover list follows library usage and records a real choice',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final services = AppServices(
        prefs: prefs,
        sourceProviders: [
          for (final id in ['anilibria', 'yani', 'kodik'])
            _TestSourceProvider(id),
        ],
      );
      final library = LibraryStore(prefs);
      final settings = PlaybackSettingsStore(prefs);
      addTearDown(services.dispose);
      addTearDown(library.dispose);
      addTearDown(settings.dispose);
      final details = ShikimoriAnimeDetails.fromJson({
        'id': 42,
        'name': 'тест',
      });
      final anime = AnimeWithSources(
        shikimoriAnime: details,
        sources: [
          for (final id in ['kodik', 'yani', 'anilibria'])
            AnimeSource(
              id: '$id-release',
              shikimoriAnime: details,
              sourceType: id,
              release: AnimeRelease.fromSnapshot({'id': 42, 'name': 'тест'})
                  .copyWith(
                    episodes: [
                      AnimeEpisode.fromJson({
                        'id': '1',
                        'ordinal': 1,
                        'hls_720': 'https://cdn.example/1.m3u8',
                      }),
                    ],
                  ),
              voiceover: GenericVoiceover(
                id: '$id-voice',
                title: 'озвучка $id',
                subtitle: 'студия',
                source: id,
              ),
            ),
        ],
      );
      final router = GoRouter(
        initialLocation: '/voices',
        routes: [
          GoRoute(
            path: '/voices',
            builder: (context, state) =>
                VoiceoverScreen(animeWithSources: anime),
          ),
          GoRoute(
            path: '/anime/shikimori/:id/voices/:voice/episodes',
            builder: (context, state) =>
                const Scaffold(body: Text('выбор серии')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: services),
            ChangeNotifierProvider.value(value: library),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: MaterialApp.router(
            theme: buildAppTheme(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder header(String id) =>
          find.byKey(ValueKey('source-library-header-$id'));
      expect(find.text('все источники'), findsNothing);
      expect(find.byType(VoiceOptionTile), findsOneWidget);
      expect(find.text('озвучка anilibria'), findsOneWidget);
      expect(
        tester.getTopLeft(header('anilibria')).dy,
        lessThan(tester.getTopLeft(header('yani')).dy),
      );
      expect(
        tester.getTopLeft(header('yani')).dy,
        lessThan(tester.getTopLeft(header('kodik')).dy),
      );
      await services.recordSourceSelection('kodik');
      await tester.pumpAndSettle();
      expect(find.text('озвучка kodik'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'yani');
      await tester.pumpAndSettle();
      expect(find.text('ничего не найдено'), findsOneWidget);
      expect(
        tester.getTopLeft(header('kodik')).dy,
        lessThan(tester.getTopLeft(header('anilibria')).dy),
      );
      await tester.tap(header('yani'));
      await tester.pumpAndSettle();
      final voice = find.byKey(const ValueKey('voice-yani-yani-voice'));
      await tester.ensureVisible(voice);
      await tester.tap(voice);
      await tester.pumpAndSettle();
      expect(find.text('выбор серии'), findsOneWidget);
      expect(services.sourceUsage, {'kodik': 1, 'yani': 1});
      expect(services.preferredSourceOrder.take(3), [
        'yani',
        'kodik',
        'anilibria',
      ]);
    },
  );

  for (final width in [360.0, 1280.0]) {
    testWidgets(
      'opens an alternate studio source and keeps the query on back at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 880);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final services = AppServices(
          prefs: prefs,
          sourceProviders: const [
            _TestSourceProvider('yani'),
            _TestSourceProvider('kodik'),
          ],
        );
        final library = LibraryStore(prefs);
        final settings = PlaybackSettingsStore(prefs);
        addTearDown(services.dispose);
        addTearDown(library.dispose);
        addTearDown(settings.dispose);
        final fixture = animeDetails(42, playable: true);
        final release = fixture.sources.single.release.copyWith(
          episodes: [
            for (var n = 1; n <= 48; n++)
              AnimeEpisode.fromJson({'id': 'ep-$n', 'ordinal': n, 'resolver_source': 'demo', 'resolver_id': '$n'}),
          ],
        );
        library.saveProgress(releaseId: 42, episode: 34, voice: 'yani:1');
        library.saveProgress(releaseId: 42, episode: 35, voice: 'yani:1', positionSeconds: 451);
        final anime = AnimeWithSources(
          shikimoriAnime: fixture.shikimoriAnime,
          sources: [
            for (final id in ['yani', 'kodik'])
              AnimeSource(
                id: id,
                shikimoriAnime: fixture.shikimoriAnime,
                sourceType: id,
                release: release,
                voiceover: GenericVoiceover(
                  id: '$id:1',
                  title: 'AniDub',
                  subtitle: '',
                  source: id,
                ),
              ),
          ],
        );
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => VoiceoverScreen(animeWithSources: anime),
            ),
            GoRoute(
              path: '/anime/shikimori/:id/voices/:voice/episodes',
              builder: (_, state) => EpisodesScreen(
                animeWithSources: state.extra! as AnimeWithSources,
                voiceId: state.pathParameters['voice']!,
                initialEpisodeOrdinal: int.tryParse(
                  state.uri.queryParameters['episode'] ?? '',
                ),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: services),
              ChangeNotifierProvider.value(value: library),
              ChangeNotifierProvider.value(value: settings),
            ],
            child: MaterialApp.router(
              theme: buildAppTheme(),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('anidub'), findsOneWidget);
        expect(find.text('смотрели серию 35'), findsOneWidget);
        expect(find.text('2 перевода · 2 источника'), findsOneWidget);
        expect(find.byTooltip('обновить источники'), findsOneWidget);
        Future<void> findStudio() async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pump();
        }

        await findStudio();
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.focusNode!.hasFocus, isTrue);
        await tester.enterText(find.byType(TextField), 'анидуб');
        await tester.pumpAndSettle();
        await findStudio();
        expect(
          field.controller!.selection.textInside(field.controller!.text),
          'анидуб',
        );
        if (width == 360) {
          tester.view.viewInsets = const FakeViewPadding(bottom: 320);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('voice-yani-yani:1')).hitTestable(),
            findsOneWidget,
          );
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const ValueKey('source-library-header-kodik')));
        await tester.pumpAndSettle();
        expect(find.text('смотрели серию 35'), findsNothing);
        await tester.tap(
          find.byKey(const ValueKey('voice-kodik-kodik:1')),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<EpisodesScreen>(find.byType(EpisodesScreen)).voiceId,
          'kodik:1',
        );
        final current = find.byWidgetPredicate(
          (widget) =>
              widget is EpisodeCard &&
              widget.current &&
              widget.episode.ordinal == 35,
        );
        expect(current.hitTestable(), findsOneWidget);
        final watched = find.byWidgetPredicate((w) => w is EpisodeCard && w.watched);
        expect(tester.widget<EpisodeCard>(watched).episode.ordinal, 34);
        expect(find.text('просмотрено').hitTestable(), findsOneWidget);
        expect(find.byTooltip('просмотрено'), findsOneWidget);
        expect(library.progressFor(42)?.voice, 'yani:1');
        expect(services.sourceUsage, {'kodik': 1});
        router.pop();
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'анидуб',
        );
        expect(find.text('anidub'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final width in [320.0, 1280.0]) {
    testWidgets('translation filters work at $width px with large text', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final services = AppServices(prefs: prefs);
      final library = LibraryStore(prefs);
      final settings = PlaybackSettingsStore(prefs);
      addTearDown(services.dispose);
      addTearDown(library.dispose);
      addTearDown(settings.dispose);
      final details = ShikimoriAnimeDetails.fromJson({
        'id': 42,
        'name': 'test',
      });
      final sources = [
        for (final title in [
          'русская студия',
          'English dub',
          'Оригинал',
          'English subtitles',
        ])
          AnimeSource(
            id: title,
            shikimoriAnime: details,
            release: AnimeRelease.fromSnapshot({'id': 42, 'name': 'test'})
                .copyWith(
                  episodes: [
                    AnimeEpisode.fromJson({
                      'id': '1',
                      'ordinal': 1,
                      'hls_720': 'https://cdn.example/1.m3u8',
                    }),
                  ],
                ),
            voiceover: GenericVoiceover(
              id: title,
              title: title,
              subtitle: 'источник',
              source: 'test',
              translation: TranslationInfo.fromProvider(title: title),
            ),
            sourceType: 'HDRezka',
          ),
      ];
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: services),
            ChangeNotifierProvider.value(value: library),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.8)),
              child: child!,
            ),
            home: VoiceoverScreen(
              animeWithSources: AnimeWithSources(
                shikimoriAnime: details,
                sources: sources,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('hdrezka'), findsWidgets);
      expect(find.text('русская студия'), findsOneWidget);
      expect(find.text('все'), findsNothing);
      expect(find.byKey(const ValueKey('voice-sort')), findsNothing);
      expect(find.text('english subtitles'), findsNothing);
      await tester.tap(find.text('日本'));
      await tester.pumpAndSettle();
      expect(find.text('русская студия'), findsNothing);
      expect(find.text('english subtitles'), findsOneWidget);
      expect(find.text('оригинал'), findsOneWidget);
      expect(find.text('субтитры · английский'), findsOneWidget);
      expect(settings.voiceLanguage, MediaLanguage.russian);
      expect(tester.takeException(), isNull);
      expect(settings.audioLanguage, AudioLanguagePreference.auto);
      await tester.tap(find.text('ру'));
      await tester.pumpAndSettle();
      expect(find.text('ничего не найдено'), findsNothing);
      expect(find.text('русская студия'), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (width == 320) {
        tester.view.physicalSize = const Size(320, 570);
        await tester.pumpAndSettle();
        final search = find.byType(TextField);
        final searchRect = tester.getRect(search);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -540));
        await tester.pumpAndSettle();
        expect(tester.getRect(search), searchRect);
        expect(search.hitTestable(), findsOneWidget);
        expect(
          tester.getTopLeft(find.byType(CustomScrollView)).dy,
          greaterThan(tester.getBottomLeft(find.byTooltip('назад')).dy),
        );
        await tester.enterText(search, 'русская');
        await tester.pumpAndSettle();
        expect(find.text('русская студия').hitTestable(), findsOneWidget);
        tester.view.physicalSize = const Size(1920, 1200);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);
        expect(find.text('русская студия').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
}

class _TestSourceProvider implements SourceProvider {
  const _TestSourceProvider(this.id);

  @override
  final String id;

  @override
  String get displayName => id;

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async => const [];

  @override
  Future<UnifiedSource?> getSource(String sourceId) async => null;

  @override
  Future<List<UnifiedSource>> search(String query) async => const [];
}
