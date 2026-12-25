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
import 'package:anishka/ui/voices/voiceover_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
            sourceType: switch (title) {
              'русская студия' || 'English dub' => 'HDRezka',
              _ => 'Sibnet',
            },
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
      expect(find.text('hdrezka'), findsOneWidget);
      expect(find.text('русская студия'), findsNothing);
      if (width > 700) {
        final firstLibrary = find.text('hdrezka').first;
        await tester.ensureVisible(firstLibrary);
        await tester.tap(firstLibrary);
        await tester.pumpAndSettle();
        final secondLibrary = find.text('sibnet').first;
        await tester.ensureVisible(secondLibrary);
        await tester.tap(secondLibrary);
        await tester.pumpAndSettle();
        expect(find.text('русская студия'), findsOneWidget);
        expect(find.text('оригинал'), findsWidgets);
      }
      final japanese = find.byKey(const ValueKey('audio-filter-ja'));
      await tester.ensureVisible(japanese);
      await tester.tap(japanese);
      await tester.pumpAndSettle();
      expect(find.text('english dub'), findsNothing);
      final subtitles = find.byKey(
        const ValueKey('translation-filter-subtitles'),
      );
      await tester.ensureVisible(subtitles);
      await tester.tap(subtitles);
      await tester.pumpAndSettle();
      expect(find.text('english subtitles'), findsOneWidget);
      expect(find.text('оригинал'), findsOneWidget); // The filter chip only.
      expect(find.text('аудио · японский'), findsOneWidget);
      expect(find.text('субтитры · английский'), findsOneWidget);
      final english = find.byKey(const ValueKey('audio-filter-en'));
      await tester.ensureVisible(english);
      await tester.tap(english);
      await tester.pumpAndSettle();
      expect(find.text('ничего не найдено'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(settings.audioLanguage, AudioLanguagePreference.auto);
      final reset = find.byTooltip('сбросить фильтры');
      await tester.ensureVisible(reset);
      await tester.pumpAndSettle();
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(find.text('ничего не найдено'), findsNothing);
      expect(
        find.text('русская студия'),
        width > 700 ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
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
