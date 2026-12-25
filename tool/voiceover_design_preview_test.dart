import 'dart:io';
import 'dart:ui' as ui;

import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/models/voiceover_brand.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:anishka/ui/player/widgets/player_voice_label.dart';
import 'package:anishka/ui/voices/voiceover_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('capture voiceover logos and monograms across themes and sizes', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await (FontLoader('VoiceLabelJP')
            ..addFont(rootBundle.load('assets/fonts/VoiceLabelJP.otf')))
          .load();
      for (final family in ['Onest', 'Unbounded', 'Phosphor']) {
        final loader = FontLoader(family);
        for (final weight in family == 'Phosphor' ? [null] : [400, 600, 700]) {
          loader.addFont(
            rootBundle.load(
              'assets/fonts/$family${weight == null ? '' : '-$weight'}.ttf',
            ),
          );
        }
        await loader.load();
      }
    });
    // ignore: invalid_use_of_visible_for_testing_member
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
      'name': 'токийские мстители: битва трёх небожителей',
    });
    final voices = [
      for (final brand in VoiceoverBrands.all)
        GenericVoiceover(
          id: brand.id,
          title: brand.name,
          subtitle: 'студия озвучивания',
          source: 'yani',
        ),
      const GenericVoiceover(
        id: 'unknown',
        title: 'новая студия',
        subtitle: 'команда без логотипа',
        source: 'yani',
      ),
      const GenericVoiceover(
        id: 'subs',
        title: 'anibreeze',
        subtitle: 'субтитры',
        source: 'yani',
        translation: TranslationInfo(
          kind: TranslationKind.subtitles,
          audioLanguage: MediaLanguage.japanese,
          subtitleLanguage: MediaLanguage.russian,
        ),
      ),
    ];
    final anime = AnimeWithSources(
      shikimoriAnime: details,
      sources: [
        for (final id in ['yani', 'kodik', 'anilib.me'])
          for (final voice in voices)
            AnimeSource(
              id: '$id-${voice.id}',
              shikimoriAnime: details,
              voiceover: id == 'yani'
                  ? voice
                  : GenericVoiceover(
                      id: '$id-${voice.id}',
                      title: voice.title,
                      subtitle: id,
                      source: id,
                      translation: voice.translation,
                    ),
              sourceType: id,
              release:
                  AnimeRelease.fromSnapshot({'id': 42, 'name': 'выбор озвучки'})
                      .copyWith(
                        episodes: [
                          for (var ordinal = 1; ordinal <= 12; ordinal++)
                            AnimeEpisode.fromJson({
                              'id': '$ordinal',
                              'ordinal': ordinal,
                              'hls_720': 'https://cdn.example/1.m3u8',
                            }),
                        ],
                      ),
            ),
      ],
    );
    final boundary = GlobalKey();
    var palette = ThemePalette.defaultPalette;
    var textScale = 1.0;
    var iconScale = 1.0;
    Widget page = VoiceoverScreen(animeWithSources: anime);
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<void> pump() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: services),
            ChangeNotifierProvider.value(value: library),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildAppTheme(palette: palette, iconScale: iconScale),
              scrollBehavior: const AppScrollBehavior(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: ColoredBox(color: AppColors.background, child: child!),
              ),
              home: page,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final context = tester.element(find.byType(Scaffold).first);
        await Future.wait([
          for (final brand in VoiceoverBrands.all)
            precacheImage(AssetImage(brand.assetPath), context),
        ]);
      });
      await tester.pumpAndSettle();
    }

    Future<void> screenshot(String name) async {
      expect(tester.takeException(), isNull, reason: name);
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await render.toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        final path = File('/tmp/opencode/anishka-voiceovers/$name.png');
        await path.parent.create(recursive: true);
        await path.writeAsBytes(bytes.buffer.asUint8List());
        image.dispose();
      });
    }

    await pump();
    await screenshot('list-desktop');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('voice-yani-unknown')),
      230,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await screenshot('list-desktop-monogram');

    tester.view.physicalSize = const Size(390, 844);
    await pump();
    await screenshot('list-mobile');
    await tester.tap(find.byKey(const ValueKey('audio-filter-ja')));
    await tester.pumpAndSettle();
    await screenshot('list-mobile-japanese');
    await tester.tap(find.byKey(const ValueKey('audio-filter-ru')));
    await tester.pumpAndSettle();
    iconScale = 1.2;
    textScale = 1.6;
    await pump();
    await tester.ensureVisible(find.byKey(const ValueKey('voice-yani-anidub')));
    await tester.pumpAndSettle();
    await screenshot('list-mobile-large');

    page = Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'иконки озвучек',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 18,
                runSpacing: 18,
                children: [
                  for (final voice in voices)
                    SizedBox(
                      width: 130,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          VoiceAvatar(title: voice.title),
                          const SizedBox(height: 8),
                          Text(
                            voice.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 32),
              const Text('в плеере'),
              const SizedBox(height: 12),
              for (final voice in voices.take(3)) ...[
                PlayerVoiceLabel(
                  label: 'серия 1 · ${voice.title}',
                  voice: voice,
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
    tester.view.physicalSize = const Size(1000, 900);
    textScale = 1;
    iconScale = 1;
    await pump();
    await screenshot('logos-dark');
    palette = ThemePalette.defaultPalette.withColors({
      'background': 0xfff1f1f1,
      'background-lift': 0xffffffff,
      'surface': 0xffffffff,
      'surface-high': 0xffe5e5e5,
      'text': 0xff111111,
      'text-soft': 0xff333333,
      'text-muted': 0xff555555,
      'border': 0xffcccccc,
      'border-strong': 0xffaaaaaa,
    });
    await pump();
    await screenshot('logos-light');
  });
}
