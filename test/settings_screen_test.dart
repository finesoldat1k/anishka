import 'package:anishka/core/services/app_services.dart';
import 'package:anishka/core/cache/cache_service.dart';
import 'package:anishka/core/storage/app_settings_store.dart';
import 'package:anishka/core/storage/playback_settings_store.dart';
import 'package:anishka/core/theme/app_colors.dart';
import 'package:anishka/core/theme/app_scroll_behavior.dart';
import 'package:anishka/core/theme/app_theme.dart';
import 'package:anishka/core/theme/theme_palette.dart';
import 'package:anishka/features/about/about_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final width in [360.0, 1280.0]) {
    testWidgets('settings sections fit a $width px viewport', (tester) async {
      final services = await _pumpSettings(tester, Size(width, 900));
      expect(find.byType(Tab), findsNWidgets(5));
      expect(find.text('вид каталога'), findsOneWidget);
      final settings = Provider.of<AppSettingsStore>(
        tester.element(find.byType(AboutScreen)),
        listen: false,
      );

      await tester.ensureVisible(find.text('маленькие'));
      await tester.tap(find.text('маленькие'));
      await tester.pumpAndSettle();
      expect(settings.iconSize, AppIconSize.small);

      await tester.ensureVisible(find.text('компактные'));
      await tester.tap(find.text('компактные'));
      await tester.pumpAndSettle();
      expect(settings.animeCardSize, AnimeCardSize.compact);

      await tester.ensureVisible(find.text('просторная'));
      await tester.tap(find.text('просторная'));
      await tester.pumpAndSettle();
      expect(settings.density, InterfaceDensity.comfortable);

      await tester.ensureVisible(find.text('сбросить вид'));
      await tester.tap(find.text('сбросить вид'));
      await tester.pumpAndSettle();
      expect(settings.isAppearanceDefault, isTrue);

      for (final section in ['плеер', 'источники', 'данные', 'о приложении']) {
        final tab = find.descendant(
          of: find.byType(TabBar),
          matching: find.text(section),
        );
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: section);
        if (section == 'плеер') {
          expect(find.text('предпочитаемое качество'), findsOneWidget);
          expect(find.text('следующие серии'), findsOneWidget);
          final autoNext = find.byKey(
            const ValueKey('auto-next-episode-switch'),
          );
          expect(tester.widget<Switch>(autoNext).value, isFalse);
          await tester.ensureVisible(autoNext);
          await tester.tap(autoNext);
          await tester.pumpAndSettle();
          expect(tester.widget<Switch>(autoNext).value, isTrue);
          expect(find.text('за 2 минуты'), findsOneWidget);
        }
        if (section == 'источники') {
          expect(find.text('приоритет источников видео'), findsOneWidget);
        }
        if (section == 'данные') {
          expect(find.text('прокси изображений'), findsOneWidget);
          final clear = find.text('очистить');
          await tester.ensureVisible(clear);
          await tester.tap(clear);
          await tester.pumpAndSettle();
          expect(services.clears, 1);
        }
        if (section == 'о приложении') {
          expect(find.text('что это'), findsOneWidget);
        }
      }
    });
  }

  testWidgets('theme choices apply immediately and reset to graphite', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(1280, 900));
    final settings = Provider.of<AppSettingsStore>(
      tester.element(find.byType(AboutScreen)),
      listen: false,
    );

    expect(find.text('графит'), findsOneWidget);
    expect(find.text('аметист'), findsOneWidget);
    expect(find.text('океан'), findsOneWidget);
    expect(find.text('лес'), findsOneWidget);
    expect(find.text('сакура'), findsOneWidget);
    expect(find.text('закат'), findsOneWidget);
    expect(find.text('север'), findsOneWidget);
    expect(find.text('янтарь'), findsOneWidget);
    expect(find.text('монохром'), findsOneWidget);

    await tester.ensureVisible(find.text('аметист'));
    await tester.tap(find.text('аметист'));
    await tester.pumpAndSettle();
    expect(settings.themeId, AppThemeDefinition.violet.id);
    expect(AppColors.planned, Color(ThemePalette.violet['planned']));

    await tester.ensureVisible(find.text('сбросить тему'));
    await tester.tap(find.text('сбросить тему'));
    await tester.pumpAndSettle();
    expect(settings.themeId, AppThemeDefinition.graphite.id);
    expect(AppColors.planned, Color(ThemePalette.defaultPalette['planned']));
  });

  testWidgets('data tab exposes JSON export and import actions', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(1280, 900));
    await tester.tap(find.text('данные'));
    await tester.pumpAndSettle();

    expect(find.text('экспортировать JSON'), findsOneWidget);
    expect(find.text('импортировать JSON'), findsOneWidget);
    expect(find.text('экспортировать конфиг'), findsOneWidget);
    expect(find.text('импортировать конфиг'), findsOneWidget);
  });

  testWidgets('selected custom theme can be removed from settings', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(1280, 900));
    final settings = Provider.of<AppSettingsStore>(
      tester.element(find.byType(AboutScreen)),
      listen: false,
    );
    final theme = settings.importCssTheme(
      name: 'удалить в тесте',
      css: ThemePalette.forest.toCss(),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('удалить выбранную тему'));
    await tester.tap(find.text('удалить выбранную тему'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('удалить').last);
    await tester.pumpAndSettle();

    expect(settings.themes.any((item) => item.id == theme.id), isFalse);
    expect(settings.themeId, AppThemeDefinition.graphite.id);
  });

  testWidgets('one Linux mouse notch animates the player settings page', (
    tester,
  ) async {
    await _pumpSettings(
      tester,
      const Size(1280, 650),
      platform: TargetPlatform.linux,
    );
    await tester.tap(find.text('плеер'));
    await tester.pumpAndSettle();

    final volume = find.text('громкость');
    final at = tester.getCenter(volume);
    expect(tester.getRect(find.byType(TabBar)).contains(at), isFalse);
    final position = Scrollable.of(
      tester.element(volume),
      axis: Axis.vertical,
    ).position;
    final start = position.pixels;
    expect(position.maxScrollExtent - start, greaterThan(53));

    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: at,
        scrollDelta: const Offset(0, 53),
      ),
    );
    expect(position.pixels, start);

    await tester.pump(); // Start the ticker before advancing one frame.
    await tester.pump(const Duration(milliseconds: 16));
    expect(position.pixels, allOf(greaterThan(start), lessThan(start + 53)));
    await tester.pumpAndSettle();
    expect(position.pixels, start + 53);
  }, skip: kIsWeb);
}

Future<_Services> _pumpSettings(
  WidgetTester tester,
  Size size, {
  TargetPlatform? platform,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = AppSettingsStore(prefs);
  final playback = PlaybackSettingsStore(prefs);
  final services = _Services(prefs);
  addTearDown(settings.dispose);
  addTearDown(playback.dispose);
  addTearDown(services.dispose);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: playback),
        ChangeNotifierProvider<AppServices>.value(value: services),
      ],
      child: MaterialApp(
        theme: buildAppTheme().copyWith(platform: platform),
        scrollBehavior: const AppScrollBehavior(),
        home: const AboutScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return services;
}

class _Services extends AppServices {
  _Services(SharedPreferences prefs) : super(prefs: prefs);
  int clears = 0;
  @override
  Future<CacheStats> cacheStats() async => CacheStats.empty;
  @override
  Future<void> clearCache() async {
    clears++;
    notifyListeners();
  }
}
