import 'dart:async';

import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/cache/unified_cache.dart' show UnifiedCache;
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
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
import 'package:anishka/ui/core/widgets/anime_grid.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/catalog_search_field.dart';
import 'package:anishka/ui/core/widgets/episode_card.dart';
import 'package:anishka/ui/core/widgets/gradient_button.dart';
import 'package:anishka/ui/core/widgets/selection_card.dart';
import 'package:anishka/ui/core/widgets/subpage_header.dart';
import 'package:anishka/ui/details/widgets/details_hero.dart';
import 'package:anishka/ui/details/widgets/related_releases.dart';
import 'package:anishka/ui/details/widgets/trailer_section.dart';
import 'package:anishka/ui/episodes/episodes_screen.dart';
import 'package:anishka/ui/home/home_screen.dart';
import 'package:anishka/ui/home/ongoing_screen.dart';
import 'package:anishka/ui/player/player_screen.dart';
import 'package:anishka/ui/player/widgets/episode_picker_sheet.dart';
import 'package:anishka/ui/player/widgets/player_bottom_controls.dart';
import 'package:anishka/ui/related/related_screen.dart';
import 'package:anishka/ui/search/search_screen.dart';
import 'package:anishka/ui/settings/settings_screen.dart';
import 'package:anishka/ui/voices/voiceover_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _viewports = [
  (size: Size(320, 640), scale: 1.0),
  (size: Size(390, 844), scale: 1.8),
  (size: Size(600, 960), scale: 1.3),
  (size: Size(740, 360), scale: 1.6),
  (size: Size(900, 700), scale: 1.0),
  (size: Size(1920, 1080), scale: 1.25),
  (size: Size(2560, 1440), scale: 1.0),
];

final _details = ShikimoriAnimeDetails(
  id: 42,
  name: 'a long anime title that needs several lines',
  russian: 'очень длинное название аниме, которое занимает несколько строк',
  kind: 'tv',
  score: '8.5',
  status: 'ongoing',
  episodes: 1234,
  episodesAired: 123,
  image: const ShikimoriImage(),
  url: '/animes/42',
);

void main() {
  for (final viewport in _viewports) {
    final label =
        '${viewport.size.width}×${viewport.size.height}, '
        'text ${viewport.scale}';

    testWidgets('ongoing refresh and search remain usable at $label', (
      tester,
    ) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      await fixture.pump(tester, const HomeScreen());
      for (final key in ['ongoing-see-all', 'ongoing-refresh']) {
        final action = find.byKey(ValueKey(key));
        expect(action.hitTestable(), findsOneWidget);
        final bounds = tester.getRect(action);
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(viewport.size.width));
      }
      await tester.tap(find.byKey(const ValueKey('ongoing-refresh')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await fixture.pump(tester, const OngoingScreen());
      _expectBackAtTop(tester);
      final input = find.byType(TextField);
      expect(input.hitTestable(), findsOneWidget);
      await tester.enterText(input, 'Фрирен');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding(
        bottom: viewport.size.height * .45,
      );
      await tester.pumpAndSettle();
      expect(input.hitTestable(), findsOneWidget);
      final clear = find.byTooltip('очистить');
      expect(clear.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(clear).right,
        lessThanOrEqualTo(viewport.size.width),
      );
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'related releases align the action and clip the rail at $label',
      (tester) async {
        final fixture = await _Fixture.create(
          tester,
          viewport.size,
          viewport.scale,
        );
        var opened = false;
        await fixture.pump(
          tester,
          Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: RelatedReleases(
                  items: await fixture.services.repository.getPopular(),
                  compact: viewport.size.width < 760,
                  onOpen: (_) {},
                  onViewAll: () => opened = true,
                ),
              ),
            ),
          ),
        );
        final section = tester.getRect(find.byType(RelatedReleases));
        final heading = tester.getRect(find.text('связанные релизы'));
        final action = find.widgetWithText(AppInkWell, 'смотреть все');
        final button = tester.getRect(action);
        expect(button.right, closeTo(section.right, 0.1));
        expect(button.center.dy, closeTo(heading.center.dy, 0.1));
        expect(button.left, greaterThanOrEqualTo(heading.right));
        final rail = find.descendant(
          of: find.byType(RelatedReleases),
          matching: find.byType(ListView),
        );
        expect(tester.widget<ListView>(rail).clipBehavior, Clip.hardEdge);
        await tester.drag(rail, const Offset(-180, 0));
        await tester.pumpAndSettle();
        expect(tester.getRect(action).right, closeTo(section.right, 0.1));
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pump();
        expect(opened, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('details actions fit and remain usable at $label', (
      tester,
    ) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      final snapshot = AnimeRelease.fromShikimoriDetails(_details);
      await fixture.pump(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: DetailsHero(
              anime: AnimeWithSources(
                shikimoriAnime: _details,
                sources: const [],
              ),
              librarySnapshot: snapshot,
              compact: viewport.size.width < 760,
              onPlay: () {},
              onToggleFavorite: () => fixture.library.toggleFavorite(snapshot),
              onSelectStatus: (status) =>
                  fixture.library.setStatus(snapshot, status),
              onRemoveStatus: () => fixture.library.setStatus(snapshot, null),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      final play = find.widgetWithText(GradientButton, 'воспроизвести');
      final favorite = find.widgetWithText(GradientButton, 'в избранное');
      final heroRect = tester.getRect(find.byType(DetailsHero));
      for (final action in [play, favorite]) {
        final rect = tester.getRect(action);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(viewport.size.width));
        expect(rect.bottom, lessThanOrEqualTo(heroRect.bottom));
        expect(rect.height, greaterThanOrEqualTo(48));
      }
      if (viewport.size.width < 760) {
        expect(
          tester.getSize(play).width,
          greaterThan(viewport.size.width * 0.8),
        );
      }
      await tester.ensureVisible(favorite);
      await tester.tap(favorite);
      await tester.pumpAndSettle();
      expect(fixture.library.isFavorite(snapshot.libraryId), isTrue);

      final bookmark = find.byTooltip('закладка');
      await tester.ensureVisible(bookmark);
      await tester.tap(bookmark);
      await tester.pumpAndSettle();
      expect(
        find.text('сохраните тайтл в нужном разделе библиотеки'),
        findsOneWidget,
      );
      final watching = find.widgetWithText(
        SelectionCard,
        CollectionStatus.watching.label,
      );
      await tester.ensureVisible(watching);
      await tester.tap(watching);
      await tester.pumpAndSettle();
      expect(
        fixture.library.statusOf(snapshot.libraryId),
        CollectionStatus.watching,
      );
    });

    testWidgets('catalog preserves poster proportions at $label', (
      tester,
    ) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      await fixture.pump(
        tester,
        Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverAnimeGrid(
                  items: [_details, _details],
                  onTap: (_) {},
                ),
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final image in find.byType(AppImage).evaluate()) {
        final size = tester.getSize(find.byWidget(image.widget));
        expect(size.width / size.height, closeTo(2 / 3, 0.01));
      }
    });

    testWidgets('home and empty library scroll at $label', (tester) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      await fixture.pump(tester, const HomeScreen());
      expect(tester.takeException(), isNull);
      expect(find.byType(AnimeCard), findsWidgets);

      fixture.settings.setViewMode(AnimeViewMode.list);
      await tester.pumpAndSettle();
      expect(find.byType(AnimeListTile), findsWidgets);
      expect(tester.takeException(), isNull);

      final favorites = find.text('избранное');
      await tester.ensureVisible(favorites);
      await tester.tap(favorites);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('search history fits with the keyboard open at $label', (
      tester,
    ) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      fixture.search.addToHistory('очень длинный поисковый запрос ' * 4);
      tester.view.viewInsets = FakeViewPadding(
        bottom: viewport.size.height < 500 ? 100 : 240,
      );
      await fixture.pump(tester, const SearchScreen());
      final fieldBounds = tester.getRect(find.byType(CatalogSearchField));
      final backBounds = tester.getRect(find.byTooltip('назад'));
      expect(backBounds.size, const Size(48, 48));
      if (fieldBounds.left >= 76) {
        _expectBackAtTop(tester);
        expect(fieldBounds.top, backBounds.top);
        expect(backBounds.right + 12, lessThanOrEqualTo(fieldBounds.left));
      } else {
        expect(backBounds.left, fieldBounds.left);
        expect(backBounds.top, greaterThanOrEqualTo(fieldBounds.bottom + 10));
      }
      expect(backBounds.overlaps(fieldBounds), isFalse);
      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsOneWidget);
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byTooltip('назад')), backBounds);
      expect(tester.getRect(find.byType(CatalogSearchField)), fieldBounds);
    });

    testWidgets('settings choices fit and remain usable at $label', (
      tester,
    ) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      await fixture.pump(tester, const SettingsScreen());
      _expectBackAtTop(tester);
      expect(tester.takeException(), isNull);
      for (final section in [
        'темы',
        'видео',
        'аудио',
        'субтитры',
        'воспроизведение',
        'библиотека',
        'источники',
        'данные',
        'о приложении',
      ]) {
        await _selectSettingsSection(tester, section);
        expect(tester.takeException(), isNull, reason: section);
        if (section == 'аудио') {
          expect(
            find.byKey(const ValueKey('playback-volume-slider')),
            findsOneWidget,
          );
          expect(find.text('язык аудиодорожки'), findsOneWidget);
        }
        if (section == 'воспроизведение') {
          expect(
            find.byKey(const ValueKey('skip-seconds-field')),
            findsOneWidget,
          );
        }
        if (section == 'субтитры') {
          expect(find.text('язык субтитров'), findsOneWidget);
        }
        if (section == 'видео') {
          final decoder = find.widgetWithText(SelectionCard, 'совместимость');
          await tester.ensureVisible(decoder);
          await tester.tap(decoder);
          await tester.pumpAndSettle();
          expect(fixture.playback.decoder, VideoDecoderPreset.safe);
          final reset = find.byKey(const ValueKey('settings-reset'));
          await tester.ensureVisible(reset);
          await tester.tap(reset);
          await tester.pumpAndSettle();
          expect(fixture.playback.decoder, VideoDecoderPreset.auto);
          expect(tester.takeException(), isNull, reason: 'player preferences');
        }
        if (section == 'данные') {
          expect(find.byType(DropdownButton<String>), findsNothing);
          final proxy = find.byKey(const ValueKey('proxy-r.jina.ai'));
          await tester.ensureVisible(proxy);
          await tester.tap(proxy);
          await tester.pumpAndSettle();
          expect(fixture.settings.preferredProxy, 'r.jina.ai');
          expect(tester.widget<SelectionCard>(proxy).selected, isTrue);
          final auto = find.byKey(const ValueKey('proxy-auto'));
          await tester.ensureVisible(auto);
          await tester.tap(auto);
          await tester.pumpAndSettle();
          expect(fixture.settings.preferredProxy, isNull);
          expect(tester.widget<SelectionCard>(auto).selected, isTrue);
          expect(tester.widget<SelectionCard>(proxy).selected, isFalse);
          final cardSize = tester.getSize(auto);
          for (final card in find.byType(SelectionCard).evaluate()) {
            expect(
              tester.getSize(find.byWidget(card.widget)).width,
              cardSize.width,
            );
          }
          _expectBackAtTop(tester);
        }
      }
    });

    testWidgets('episode picker reveals the current episode at $label', (
      tester,
    ) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      await fixture.pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showEpisodePickerSheet(
                context,
                episodes: [
                  for (var ordinal = 1; ordinal <= 150; ordinal++)
                    AnimeEpisode.fromJson({
                      'id': 'episode-$ordinal',
                      'ordinal': ordinal,
                      'duration': 1440,
                      'hls_1080': 'https://example.com/$ordinal.m3u8',
                    }),
                ],
                voiceTitle: 'студия с длинным названием',
                currentOrdinal: 120,
              ),
              child: const Text('открыть'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('открыть'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final current = find.byWidgetPredicate(
        (widget) => widget is EpisodeCard && widget.current,
      );
      expect(current.hitTestable(), findsOneWidget);
      await tester.tap(current);
      await tester.pumpAndSettle();
      expect(find.byType(EpisodeCard), findsNothing);
    });

    testWidgets('trailer keeps a visible 16:9 surface at $label', (
      tester,
    ) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      await fixture.pump(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: TrailerSection(
              trailerYoutubeId: 'test',
              trailerThumbnail: null,
              trailerTitle: 'трейлер',
              compact: viewport.size.width < 760,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final image = tester.getSize(find.byType(AppImage));
      expect(image.width / image.height, closeTo(16 / 9, 0.02));
      expect(image.width, lessThanOrEqualTo(viewport.size.width - 32));
    });

    testWidgets('player controls fit at $label', (tester) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final release = AnimeRelease.fromShikimoriDetails(_details).copyWith(
        episodes: [
          for (var ordinal = 1; ordinal <= 3; ordinal++)
            AnimeEpisode.fromJson({
              'id': 'episode-$ordinal',
              'ordinal': ordinal,
              'duration': 1440,
              'resolver_source': 'test',
              'resolver_id': '$ordinal',
            }),
        ],
      );
      await fixture.pump(
        tester,
        PlayerScreen(
          releaseId: release.id,
          episodeOrdinal: 2,
          source: AnimeSource(
            id: 'test',
            shikimoriAnime: _details,
            release: release,
            voiceover: const AniLibriaVoiceover(releaseId: 42, members: []),
            sourceType: 'test',
          ),
        ),
        settle: false,
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);
      _expectBackAtTop(tester);
      final top = tester.getRect(
        find.byKey(const ValueKey('player-top-panel')),
      );
      final bottom = tester.getRect(
        find.byKey(const ValueKey('player-bottom-panel')),
      );
      expect(top.bottom, lessThanOrEqualTo(bottom.top));
      expect(bottom.left, greaterThanOrEqualTo(0));
      expect(bottom.right, lessThanOrEqualTo(viewport.size.width));
      for (final tooltip in [
        'предыдущая серия',
        'следующая серия',
        'скорость',
      ]) {
        expect(find.byTooltip(tooltip).hitTestable(), findsOneWidget);
      }
      final skip = find.byKey(const ValueKey('player-fixed-skip'));
      expect(skip.hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('вперёд 10 секунд'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('+10 с'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('player-seek-slider')))
            .value,
        10000,
      );
      await tester.tap(find.byTooltip('назад 10 секунд'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('−10 с'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(skip);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('player-seek-slider')))
            .value,
        90000,
      );
      fixture.playback.setSkipSeconds(105);
      await tester.pump();
      expect(find.text('+1:45'), findsOneWidget);
      await tester.tap(skip);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('player-seek-slider')))
            .value,
        195000,
      );
      await tester.tap(find.byTooltip('вперёд 10 секунд'));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.tap(find.byTooltip('вперёд 10 секунд'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('+20 с'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('player-seek-slider')))
            .value,
        215000,
      );

      await tester.tap(find.byTooltip('скорость'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);
      final speed = find.byKey(const ValueKey('player-speed-slider'));
      await tester.ensureVisible(speed);
      await tester.pump();
      final speedRect = tester.getRect(speed);
      await tester.tapAt(
        Offset(
          speedRect.left + 16 + (speedRect.width - 32) * 0.75,
          speedRect.center.dy,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('player-speed-label')))
            .data,
        '1.5×',
      );
      await tester.tap(find.byTooltip('закрыть'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        tester
            .widget<PlayerBottomControls>(find.byType(PlayerBottomControls))
            .rate,
        1.5,
      );
      await tester.tap(find.byTooltip('качество'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('качество видео'), findsOneWidget);
      expect(find.widgetWithText(SelectionCard, 'авто'), findsOneWidget);
      await tester.tap(find.byTooltip('закрыть'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byTooltip('настройки видео'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);
      expect(find.text('настройки плеера'), findsOneWidget);
      final interval = find.byKey(const ValueKey('skip-seconds-field'));
      await tester.ensureVisible(interval);
      await tester.enterText(interval, '123');
      await tester.pump();
      expect(fixture.playback.skipSeconds, 123);
      final volume = find.byKey(const ValueKey('playback-volume-slider'));
      await tester.ensureVisible(volume);
      await tester.pump();
      await tester.tapAt(
        Offset(
          tester.getRect(volume).left + tester.getSize(volume).width * 0.4,
          tester.getRect(volume).center.dy,
        ),
      );
      await tester.pump();
      expect(fixture.playback.volume, inExclusiveRange(0, 100));
      final rememberedVolume = fixture.playback.volume;
      final reset = find.text('сбросить настройки плеера');
      await tester.ensureVisible(reset);
      _expectSettingsFooterRow(tester);
      final videoTab = find.text('декодер и буфер');
      await tester.ensureVisible(videoTab);
      await tester.tap(videoTab);
      await tester.pump();
      final decoder = find.widgetWithText(SelectionCard, 'совместимость');
      await tester.ensureVisible(decoder);
      await tester.tap(decoder);
      await tester.pump();
      expect(fixture.playback.decoder, VideoDecoderPreset.safe);
      final buffer = find.widgetWithText(SelectionCard, 'увеличенный');
      await tester.ensureVisible(buffer);
      await tester.tap(buffer);
      await tester.pump();
      expect(fixture.playback.buffer, VideoBufferPreset.increased);
      final previousErrorHandler = FlutterError.onError!;
      FlutterError.onError = (details) {
        FlutterError.dumpErrorToConsole(details, forceReport: true);
        previousErrorHandler(details);
      };
      addTearDown(() => FlutterError.onError = previousErrorHandler);
      final languages = find.text('аудио и субтитры');
      await tester.ensureVisible(languages);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(languages);
      await tester.pump(const Duration(milliseconds: 350));
      final japanese = find.byKey(const ValueKey('preferred-audio-japanese'));
      await tester.ensureVisible(japanese);
      await tester.pump();
      await tester.tap(japanese);
      await tester.pump();
      expect(fixture.playback.audioLanguage, AudioLanguagePreference.japanese);
      await tester.tap(find.byTooltip('закрыть'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('+2:03'), findsOneWidget);
      expect(
        tester
            .widget<PlayerBottomControls>(find.byType(PlayerBottomControls))
            .volume,
        rememberedVolume,
      );
      await tester.tap(find.byTooltip('выключить звук'));
      await tester.pump();
      expect(fixture.playback.volume, 0);
      await tester.tap(find.byTooltip('включить звук'));
      await tester.pump();
      expect(fixture.playback.volume, rememberedVolume);
      final restored = PlaybackSettingsStore(
        await SharedPreferences.getInstance(),
      );
      expect(restored.volume, rememberedVolume);
      expect(restored.skipSeconds, 123);
      expect(restored.audioLanguage, AudioLanguagePreference.japanese);
      restored.dispose();
      // Space activates the focused control rather than the player's shortcut.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      final muteIcon = find
          .descendant(
            of: find.byTooltip('выключить звук'),
            matching: find.byType(Icon),
          )
          .first;
      Focus.of(tester.element(muteIcon)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(fixture.playback.volume, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(fixture.playback.volume, rememberedVolume);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('playback subpages fit and stay centered at $label', (
      tester,
    ) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      final release = AnimeRelease.fromShikimoriDetails(_details).copyWith(
        episodes: [
          AnimeEpisode.fromJson({
            'id': 'episode-1234',
            'ordinal': 1234,
            'duration': 1440,
            'hls_1080': 'https://example.com/1234.m3u8',
          }),
        ],
      );
      const voice = AniLibriaVoiceover(releaseId: 42, members: []);
      final anime = AnimeWithSources(
        shikimoriAnime: _details,
        sources: [
          AnimeSource(
            id: 'test',
            shikimoriAnime: _details,
            release: release,
            voiceover: voice,
            sourceType: 'test',
          ),
        ],
      );
      for (final page in <Widget>[
        EpisodesScreen(animeWithSources: anime, voiceId: voice.id),
        VoiceoverScreen(animeWithSources: anime),
        RelatedScreen(items: await fixture.services.repository.getPopular()),
      ]) {
        await fixture.pump(tester, page);
        _expectBackAtTop(tester);
        expect(tester.takeException(), isNull, reason: '${page.runtimeType}');
        final header = tester.getRect(find.byType(SubpageHeader));
        expect(header.center.dx, closeTo(viewport.size.width / 2, 0.1));
        if (page is EpisodesScreen) {
          final summary = tester.getRect(
            find.byKey(const ValueKey('voice-episodes-summary')),
          );
          expect(
            summary.right,
            closeTo(header.right - (viewport.size.width < 760 ? 16 : 28), 0.1),
          );
          final episode = tester.getRect(find.byType(EpisodeCard));
          expect(episode.width, lessThanOrEqualTo(980));
          expect(episode.center.dx, closeTo(viewport.size.width / 2, 0.1));
        }
      }
    });

    testWidgets('episodes reveal a watched row beyond pagination at $label', (
      tester,
    ) async {
      final fixture = await _Fixture.create(
        tester,
        viewport.size,
        viewport.scale,
      );
      final release = AnimeRelease.fromShikimoriDetails(_details).copyWith(
        episodes: [
          for (var index = 100; index >= 1; index--)
            AnimeEpisode.fromJson({
              'id': 'episode-$index',
              'ordinal': index * 2,
              'duration': 1440,
              'hls_1080': 'https://example.com/$index.m3u8',
            }),
        ],
      );
      const voice = GenericVoiceover(
        id: 'test',
        title: 'тестовая озвучка',
        subtitle: '',
        source: 'test',
      );
      // Return to an already watched row: show both history and resume state.
      for (final ordinal in [148, 150, 148]) {
        fixture.library.saveProgress(
          releaseId: release.id,
          episode: ordinal,
          voice: voice.id,
        );
      }
      await fixture.pump(
        tester,
        EpisodesScreen(
          voiceId: voice.id,
          initialEpisodeOrdinal: 148,
          animeWithSources: AnimeWithSources(
            shikimoriAnime: _details,
            sources: [
              AnimeSource(
                id: 'test',
                shikimoriAnime: _details,
                release: release,
                voiceover: voice,
                sourceType: 'test',
              ),
            ],
          ),
        ),
      );
      final current = find.byWidgetPredicate(
        (widget) => widget is EpisodeCard && widget.current,
      );
      expect(current.hitTestable(), findsOneWidget);
      expect(tester.widget<EpisodeCard>(current).episode.ordinal, 148);
      expect(tester.widget<EpisodeCard>(current).watched, isTrue);
      expect(
        tester.getCenter(current).dy,
        closeTo(viewport.size.height / 2, 1),
      );
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _selectSettingsSection(WidgetTester tester, String section) async {
  final tab = find.byKey(ValueKey('settings-tab-$section'));
  if (tab.evaluate().isNotEmpty) {
    final target = find.descendant(of: tab, matching: find.text(section));
    await tester.ensureVisible(target);
    await tester.tap(target);
  } else {
    await tester.tap(find.byKey(const ValueKey('settings-section-selector')));
    await tester.pumpAndSettle();
    final item = find.byKey(ValueKey('settings-menu-$section'));
    final list = find.byKey(const ValueKey('settings-section-list'));
    for (var attempt = 0; attempt < 8 && item.evaluate().isEmpty; attempt++) {
      await tester.drag(list, const Offset(0, -180));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
  }
  await tester.pumpAndSettle();
}

void _expectBackAtTop(WidgetTester tester) {
  final back = find.byTooltip('назад');
  expect(back, findsOneWidget);
  expect(tester.getTopLeft(back), const Offset(16, 12));
  expect(tester.getSize(back), const Size(48, 48));
}

void _expectSettingsFooterRow(
  WidgetTester tester, {
  String resetLabel = 'сбросить настройки плеера',
}) {
  final hint = tester.getRect(find.text('настройки сохраняются автоматически'));
  final reset = tester.getRect(find.widgetWithText(TextButton, resetLabel));
  expect(hint.center.dy, closeTo(reset.center.dy, 0.1));
  expect(hint.right, lessThan(reset.left));
}

class _Fixture {
  _Fixture(SharedPreferences prefs)
    : library = LibraryStore(prefs),
      search = SearchStore(prefs),
      settings = AppSettingsStore(prefs),
      playback = PlaybackSettingsStore(prefs),
      services = _Services(prefs);

  final LibraryStore library;
  final SearchStore search;
  final AppSettingsStore settings;
  final PlaybackSettingsStore playback;
  final _Services services;
  late double scale;

  static Future<_Fixture> create(
    WidgetTester tester,
    Size size,
    double scale,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final fixture = _Fixture(await SharedPreferences.getInstance())
      ..scale = scale;
    addTearDown(fixture.library.dispose);
    addTearDown(fixture.search.dispose);
    addTearDown(fixture.settings.dispose);
    addTearDown(fixture.playback.dispose);
    addTearDown(fixture.services.dispose);
    return fixture;
  }

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    bool settle = true,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: search),
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: playback),
          ChangeNotifierProvider<AppServices>.value(value: services),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }
}

class _Services extends AppServices {
  _Services(SharedPreferences prefs) : super(prefs: prefs);
  final _testRepository = _Repository();
  @override
  UnifiedRepository get repository => _testRepository;

  @override
  Future<CacheStats> cacheStats() async => CacheStats.empty;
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

  // Leave resolution pending so the real controls render without native video
  // initialization or network access.
  final _stream = Completer<ResolvedStream?>();
  @override
  Future<ResolvedStream?> resolveStreamDetailed(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) => _stream.future;

  @override
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
    String query = '',
  }) async => [
    ShikimoriAnime(
      id: _details.id,
      name: _details.name,
      russian: _details.russian,
      kind: _details.kind,
      score: _details.score,
      status: _details.status,
      episodes: _details.episodes,
      episodesAired: _details.episodesAired,
      image: _details.image,
      url: _details.url,
    ),
  ];
}
