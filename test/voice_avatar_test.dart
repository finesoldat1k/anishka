import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:anishka/ui/player/widgets/player_voice_label.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() => AppColors.activate(ThemePalette.defaultPalette));

  test(
    'initials use letters, word boundaries and complete Unicode graphemes',
    () {
      const examples = {
        'новая студия': 'НС',
        'Unknown': 'UN',
        '[Моя] студия': 'МС',
        'studio-name': 'SN',
        '🎙️ New Studio': 'NS',
        '日本語': '日本',
        'e\u0301toile voix': 'E\u0301V',
        '': '?',
        '🎙️ — ...': '?',
      };
      for (final entry in examples.entries) {
        expect(VoiceAvatar.initials(entry.key), entry.value, reason: entry.key);
      }
    },
  );

  testWidgets(
    'an unknown studio displays a monogram without loading an image',
    (tester) async {
      await _pump(tester, const VoiceAvatar(title: 'новая студия'));
      expect(find.text('НС'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(find.byType(AppImage), findsNothing);
      expect(tester.getSize(find.byType(VoiceAvatar)), const Size.square(50));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lists and the player use the same logo across providers and aliases',
    (tester) async {
      await _pump(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VoiceAvatar(title: 'АниДуб', source: 'yani'),
            PlayerVoiceLabel(
              label: 'серия 1 · ani dub',
              voice: GenericVoiceover(
                id: 'kodik-anidub',
                title: 'ANI DUB (dub)',
                subtitle: '',
                source: 'kodik',
                logoUrl: 'https://old-cache.invalid/anime-frame.jpg',
              ),
            ),
          ],
        ),
      );
      final images = tester.widgetList<Image>(find.byType(Image));
      expect(images, hasLength(2));
      expect(
        images.map((image) => (image.image as AssetImage).assetName).toSet(),
        {'assets/voiceovers/anidub.png'},
      );
      expect(find.byType(AppImage), findsNothing);
    },
  );

  testWidgets('a failed bundled logo keeps a legible studio monogram', (
    tester,
  ) async {
    await _pump(
      tester,
      DefaultAssetBundle(
        bundle: _BrokenLogoBundle(),
        child: const VoiceAvatar(title: 'AniDub'),
      ),
    );
    await tester.runAsync(() async {
      final image = tester.widget<Image>(find.byType(Image));
      await precacheImage(
        image.image,
        tester.element(find.byType(Image)),
        onError: (_, _) {},
      );
    });
    await tester.pumpAndSettle();
    expect(find.text('AN'), findsOneWidget);
    expect(find.byKey(const ValueKey('voice-avatar-monogram')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a remote logo uses the same monogram while loading and on error',
    (tester) async {
      await _pump(
        tester,
        const VoiceAvatar(
          title: 'новая студия',
          logoUrl: 'https://logos.invalid/new-studio.png',
        ),
      );
      expect(find.text('НС'), findsOneWidget);
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      final context = tester.element(find.byType(CachedNetworkImage));
      final failed = image.errorWidget!(
        context,
        image.imageUrl,
        StateError('offline'),
      );
      await _pump(tester, SizedBox.square(dimension: 50, child: failed));
      expect(find.text('НС'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('voice-avatar-monogram')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'avatar colour is stable across case and changes with the active theme',
    (tester) async {
      Future<Color> colour(String title, ThemePalette palette) async {
        await _pump(tester, VoiceAvatar(title: title), palette: palette);
        return tester.widget<Text>(find.text('НС')).style!.color!;
      }

      final original = await colour(
        'новая студия',
        ThemePalette.defaultPalette,
      );
      final same = await colour('НОВАЯ СТУДИЯ', ThemePalette.defaultPalette);
      expect(same, original);
      final custom = ThemePalette.defaultPalette.withColors({
        for (final token in [
          'planned',
          'watching',
          'completed',
          'favorite',
          'trailer',
          'text-soft',
        ])
          token: 0xffa3e635,
      });
      expect(await colour('новая студия', custom), isNot(original));
    },
  );

  for (final palette in [
    ThemePalette.defaultPalette,
    ThemePalette.forest,
    ThemePalette.defaultPalette.withColors({
      'surface': 0xfffafafa,
      'text': 0xff202020,
      for (final token in [
        'planned',
        'watching',
        'completed',
        'favorite',
        'trailer',
        'text-soft',
      ])
        token: 0xfff8f8f8,
    }),
  ].indexed) {
    testWidgets('initials retain text contrast in palette ${palette.$1}', (
      tester,
    ) async {
      await _pump(
        tester,
        const VoiceAvatar(title: 'новая студия'),
        palette: palette.$2,
      );
      final text = tester.widget<Text>(find.text('НС')).style!.color!;
      final background =
          (tester
                      .widget<DecoratedBox>(
                        find.byKey(const ValueKey('voice-avatar-monogram')),
                      )
                      .decoration
                  as BoxDecoration)
              .color!;
      final luminances = [
        text.computeLuminance(),
        background.computeLuminance(),
      ]..sort();
      expect(
        (luminances.last + .05) / (luminances.first + .05),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  for (final scale in [.85, 1.0, 1.2]) {
    testWidgets('avatars follow icon scale $scale with enlarged system text', (
      tester,
    ) async {
      await _pump(
        tester,
        const VoiceAvatar(title: 'очень длинное название'),
        iconScale: scale,
        textScale: 2,
      );
      expect(tester.getSize(find.byType(VoiceAvatar)), Size.square(50 * scale));
      expect(find.text('ОД'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 1280.0]) {
    testWidgets(
      'player voice identity fits a $width px screen with large text',
      (tester) async {
        tester.view.physicalSize = Size(width, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _pump(
          tester,
          SizedBox(
            width: width - 160,
            child: const PlayerVoiceLabel(
              label: 'серия 12 · очень длинное название команды озвучивания',
              voice: GenericVoiceover(
                id: 'test',
                title: 'новая студия',
                subtitle: '',
                source: 'yani',
              ),
            ),
          ),
          iconScale: 1.2,
          textScale: 1.8,
        );
        expect(find.byType(VoiceAvatar), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  ThemePalette? palette,
  double iconScale = 1,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(
        palette: palette ?? ThemePalette.defaultPalette,
        iconScale: iconScale,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
  await tester.pump();
}

class _BrokenLogoBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) {
    if (key.endsWith('/anidub.png')) {
      throw FlutterError('studio logo unavailable');
    }
    return rootBundle.load(key);
  }
}
