import 'package:anishka/core/services/app_services.dart';
import 'package:anishka/core/cache/cache_service.dart';
import 'package:anishka/core/storage/app_settings_store.dart';
import 'package:anishka/core/storage/app_data_files_web.dart';
import 'package:anishka/core/storage/app_storage.dart';
import 'package:anishka/core/storage/playback_settings_store.dart';
import 'package:anishka/core/theme/app_colors.dart';
import 'package:anishka/core/theme/app_scroll_behavior.dart';
import 'package:anishka/core/theme/app_theme.dart';
import 'package:anishka/core/theme/theme_palette.dart';
import 'package:anishka/ui/icons/app_icons.dart';
import 'package:anishka/features/about/about_screen.dart';
import 'package:anishka/features/about/theme_editor.dart';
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
      expect(
        find.byKey(
          ValueKey(
            width < 640 ? 'settings-section-selector' : 'settings-tab-аудио',
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('сохраняется автоматически'), findsNothing);
      expect(find.text('вид каталога'), findsOneWidget);
      final title = tester.getRect(
        find.byKey(const ValueKey('settings-page-title')),
      );
      final navigation = tester.getRect(
        find.byKey(const ValueKey('settings-navigation')),
      );
      expect(title.left, closeTo(navigation.left, .1));
      expect(title.overlaps(tester.getRect(find.byTooltip('назад'))), isFalse);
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

      await tester.ensureVisible(find.byKey(const ValueKey('settings-reset')));
      await tester.tap(find.byKey(const ValueKey('settings-reset')));
      await tester.pumpAndSettle();
      expect(settings.isAppearanceDefault, isTrue);

      for (final section in [
        'темы',
        'видео',
        'аудио',
        'субтитры',
        'воспроизведение',
        'данные',
        'о приложении',
      ]) {
        await _selectSettingsSection(tester, section);
        expect(tester.takeException(), isNull, reason: section);
        if (section == 'видео') {
          expect(find.text('предпочитаемое качество'), findsOneWidget);
          expect(find.text('громкость'), findsNothing);
        }
        if (section == 'аудио') {
          expect(find.text('громкость'), findsOneWidget);
          expect(find.text('язык аудио'), findsOneWidget);
          expect(find.text('язык субтитров'), findsNothing);
        }
        if (section == 'субтитры') {
          expect(find.text('язык субтитров'), findsOneWidget);
          expect(find.text('язык аудио'), findsNothing);
        }
        if (section == 'воспроизведение') {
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
    await tester.tap(find.byKey(const ValueKey('settings-tab-темы')));
    await tester.pumpAndSettle();
    final settings = Provider.of<AppSettingsStore>(
      tester.element(find.byType(AboutScreen)),
      listen: false,
    );

    expect(find.text('графит'), findsNWidgets(2));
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

    await tester.ensureVisible(find.byTooltip('действия с темой'));
    await tester.tap(find.byTooltip('действия с темой'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('сбросить тему'));
    await tester.pumpAndSettle();
    expect(settings.themeId, AppThemeDefinition.graphite.id);
    expect(AppColors.planned, Color(ThemePalette.defaultPalette['planned']));
  });

  testWidgets('data tab exposes JSON export and import actions', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(1280, 900));
    await tester.tap(find.byKey(const ValueKey('settings-tab-данные')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('backup-export')), findsOneWidget);
    expect(find.byKey(const ValueKey('backup-import')), findsOneWidget);
    expect(find.byKey(const ValueKey('config-export')), findsOneWidget);
    expect(find.byKey(const ValueKey('config-import')), findsOneWidget);
  });

  testWidgets('theme selection uses a quiet border and icon-only actions', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(1280, 900));
    await tester.tap(find.byKey(const ValueKey('settings-tab-темы')));
    await tester.pumpAndSettle();

    expect(find.byTooltip('клонировать выбранную'), findsOneWidget);
    expect(find.byTooltip('экспортировать выбранную'), findsOneWidget);
    expect(find.byTooltip('действия с темой'), findsOneWidget);
    expect(find.byIcon(AppIcons.checkCircle), findsNothing);
    expect(find.byIcon(AppIcons.circle), findsNothing);
  });

  testWidgets('data paths expand as themed content-sized disclosures', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(1280, 900), useFiles: true);
    await tester.tap(find.byKey(const ValueKey('settings-tab-данные')));
    await tester.pumpAndSettle();
    final disclosure = find.byKey(const ValueKey('app-files'));
    await tester.ensureVisible(disclosure);
    await tester.tap(
      find.descendant(of: disclosure, matching: find.text('файлы приложения')),
    );
    await tester.pumpAndSettle();
    expect(find.text('копия перед импортом'), findsOneWidget);
    expect(find.byTooltip('скопировать путь: настройки'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected custom theme can be removed from settings', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(1280, 900));
    final settings = Provider.of<AppSettingsStore>(
      tester.element(find.byType(AboutScreen)),
      listen: false,
    );
    await tester.tap(find.byKey(const ValueKey('settings-tab-темы')));
    await tester.pumpAndSettle();
    final theme = (await tester.runAsync(
      () => settings.importCssTheme(
        name: 'удалить в тесте',
        css: ThemePalette.forest.toCss(),
      ),
    ))!;
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip('действия с темой'));
    await tester.tap(find.byTooltip('действия с темой'));
    await tester.pumpAndSettle();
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
      const Size(1280, 520),
      platform: TargetPlatform.linux,
    );
    await tester.tap(find.byKey(const ValueKey('settings-tab-аудио')));
    await tester.pumpAndSettle();

    final volume = find.text('громкость');
    final at = tester.getCenter(volume);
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

  for (final width in [360.0, 1280.0]) {
    testWidgets('theme editor clones and edits a theme at $width px', (
      tester,
    ) async {
      await _pumpSettings(tester, Size(width, 900));
      final settings = Provider.of<AppSettingsStore>(
        tester.element(find.byType(AboutScreen)),
        listen: false,
      );
      await _selectSettingsSection(tester, 'темы');
      await tester.ensureVisible(find.byTooltip('клонировать выбранную'));
      await tester.tap(find.byTooltip('клонировать выбранную'));
      await tester.pumpAndSettle();
      expect(find.byType(ThemeEditor), findsOneWidget);
      final name = find.byKey(const ValueKey('theme-name-field'));
      await tester.ensureVisible(name);
      await tester.enterText(name, 'моя палитра');
      final accents = find.text('акценты');
      await tester.ensureVisible(accents);
      await tester.tap(accents);
      await tester.pumpAndSettle();
      final color = find.byKey(const ValueKey('theme-color-planned'));
      await tester.ensureVisible(color);
      await tester.enterText(color, '#38BDF8');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-theme-button')));
      await tester.pumpAndSettle();
      expect(settings.selectedTheme.name, 'моя палитра');
      expect(settings.themePalette['planned'], 0xff38bdf8);
      final id = settings.themeId;
      expect(settings.themes.where((theme) => !theme.builtIn), hasLength(1));

      await tester.ensureVisible(find.text('редактировать тему'));
      await tester.tap(find.text('редактировать тему'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(name);
      await tester.enterText(name, 'после изменения');
      await tester.tap(find.byKey(const ValueKey('save-theme-button')));
      await tester.pumpAndSettle();
      expect(settings.themeId, id);
      expect(settings.selectedTheme.name, 'после изменения');
      expect(settings.themes.where((theme) => !theme.builtIn), hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('all sections menu opens a distant section on a phone', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(360, 780));
    await tester.tap(find.byTooltip('все разделы настроек'));
    await tester.pumpAndSettle();
    final subtitles = find.byKey(const ValueKey('settings-menu-субтитры'));
    await tester.ensureVisible(subtitles);
    await tester.tap(subtitles);
    await tester.pumpAndSettle();
    expect(find.text('язык субтитров'), findsOneWidget);
    expect(find.text('язык аудио'), findsNothing);
    expect(find.text('разделы настроек'), findsNothing);
  });

  testWidgets(
    'invalid editor colors cannot save and cancel restores live preview',
    (tester) async {
      await _pumpSettings(tester, const Size(1280, 900));
      final settings = Provider.of<AppSettingsStore>(
        tester.element(find.byType(AboutScreen)),
        listen: false,
      );
      await tester.tap(find.byKey(const ValueKey('settings-tab-темы')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('создать тему'));
      await tester.tap(find.text('создать тему'));
      await tester.pumpAndSettle();
      final preview = find.widgetWithText(
        SwitchListTile,
        'предпросмотр во всём приложении',
      );
      await tester.tap(preview);
      await tester.pumpAndSettle();
      final background = find.byKey(const ValueKey('theme-color-background'));
      await tester.ensureVisible(background);
      await tester.enterText(background, '#010203');
      await tester.pumpAndSettle();
      expect(settings.themePalette['background'], 0xff010203);
      expect(settings.themeId, 'graphite');
      await tester.ensureVisible(find.text('текст'));
      await tester.tap(find.text('текст'));
      await tester.pumpAndSettle();
      final text = find.byKey(const ValueKey('theme-color-text'));
      await tester.ensureVisible(text);
      await tester.enterText(text, '#010203');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('theme-validation-error')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('save-theme-button')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('отмена').last);
      await tester.pumpAndSettle();
      expect(settings.themePalette.colors, ThemePalette.defaultPalette.colors);
      expect(settings.themes.where((theme) => !theme.builtIn), isEmpty);
    },
  );
}

Future<_Services> _pumpSettings(
  WidgetTester tester,
  Size size, {
  TargetPlatform? platform,
  bool useFiles = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final storage = useFiles
      ? (await tester.runAsync(
          () => AppStorage.open(prefs, files: BrowserAppDataFiles(prefs)),
        ))!
      : null;
  final settings = AppSettingsStore(
    prefs,
    config: storage?.config,
    themeRepository: storage?.themes,
  );
  final playback = PlaybackSettingsStore(prefs, config: storage?.config);
  final services = _Services(prefs, config: storage?.config);
  if (storage != null) {
    addTearDown(storage.config.dispose);
    addTearDown(storage.themes.dispose);
  }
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

class _Services extends AppServices {
  _Services(SharedPreferences prefs, {super.config}) : super(prefs: prefs);
  int clears = 0;
  @override
  Future<CacheStats> cacheStats() async => CacheStats.empty;
  @override
  Future<void> clearCache() async {
    clears++;
    notifyListeners();
  }
}
