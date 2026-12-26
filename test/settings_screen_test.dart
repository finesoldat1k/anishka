import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';
import 'package:anishka/data/services/source_modules/source_module_store.dart';
import 'package:anishka/data/storage/app_data_files_web.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/app_storage.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/settings/settings_screen.dart';
import 'package:anishka/ui/settings/widgets/settings_disclosure.dart';
import 'package:anishka/ui/settings/widgets/theme_editor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/anime_fixtures.dart';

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
        tester.element(find.byType(SettingsScreen)),
        listen: false,
      );

      final holidaySwitch = find.byKey(
        const ValueKey('holiday-decorations-switch'),
      );
      expect(tester.widget<Switch>(holidaySwitch).value, isFalse);
      await tester.ensureVisible(holidaySwitch);
      await tester.tap(holidaySwitch);
      await tester.pumpAndSettle();
      expect(settings.holidayDecorations, isTrue);
      expect(tester.widget<Switch>(holidaySwitch).value, isTrue);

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
      expect(settings.holidayDecorations, isFalse);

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
        if (section == 'видео') {
          expect(find.text('предпочитаемое качество'), findsOneWidget);
          expect(find.text('громкость'), findsNothing);
        }
        if (section == 'аудио') {
          expect(find.text('громкость'), findsOneWidget);
          expect(find.text('язык при выборе озвучки'), findsOneWidget);
          expect(find.text('язык аудиодорожки'), findsOneWidget);
          expect(find.text('язык субтитров'), findsNothing);
        }
        if (section == 'субтитры') {
          expect(find.text('язык субтитров'), findsOneWidget);
          expect(find.text('язык аудиодорожки'), findsNothing);
        }
        if (section == 'воспроизведение') {
          expect(find.text('следующие серии'), findsOneWidget);
          final autoNext = find.byKey(
            const ValueKey('auto-next-episode-switch'),
          );
          expect(tester.widget<Switch>(autoNext).value, isFalse);
          expect(
            tester.getSemantics(autoNext).label,
            contains('переключать автоматически'),
          );
          await tester.ensureVisible(autoNext);
          await tester.tap(autoNext);
          await tester.pumpAndSettle();
          expect(tester.widget<Switch>(autoNext).value, isTrue);
          expect(find.text('за 2 минуты'), findsOneWidget);
        }
        if (section == 'данные') {
          expect(find.text('прокси изображений'), findsOneWidget);
          final proxySwitch = find.byType(Switch);
          expect(tester.getSemantics(proxySwitch).label, 'прокси изображений');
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
      tester.element(find.byType(SettingsScreen)),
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

    await tester.ensureVisible(find.byTooltip('сбросить тему'));
    await tester.tap(find.byTooltip('сбросить тему'));
    await tester.pumpAndSettle();
    expect(settings.themeId, AppThemeDefinition.graphite.id);
    expect(AppColors.planned, Color(ThemePalette.defaultPalette['planned']));
  });

  testWidgets(
    'section reset is enabled only when settings differ from defaults',
    (tester) async {
      await _pumpSettings(tester, const Size(1280, 900));
      await _selectSettingsSection(tester, 'видео');
      await tester.pumpAndSettle();

      final reset = find.byKey(const ValueKey('settings-reset'));
      var button = tester.widget<TextButton>(reset);
      expect(button.onPressed, isNull);

      final playback = Provider.of<PlaybackSettingsStore>(
        tester.element(find.byType(SettingsScreen)),
        listen: false,
      );
      playback.setBuffer(VideoBufferPreset.increased);
      await tester.pumpAndSettle();
      button = tester.widget<TextButton>(reset);
      expect(button.onPressed, isNotNull);

      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(playback.buffer, VideoBufferPreset.standard);
      expect(tester.widget<TextButton>(reset).onPressed, isNull);
    },
  );

  testWidgets(
    'library shows visits, playback and full backups separately from configuration',
    (tester) async {
      await _pumpSettings(tester, const Size(1280, 900), useFiles: true);
      final library = tester
          .element(find.byType(SettingsScreen))
          .read<LibraryStore>();
      final anime = animeDetails(21, playable: true).sources.single.release;
      library
        ..recordOpened(20)
        ..toggleFavorite(anime)
        ..setStatus(anime, CollectionStatus.watching)
        ..saveProgress(releaseId: 21, episode: 1, voice: 'a')
        ..saveProgress(releaseId: 21, episode: 5, voice: 'b')
        ..saveProgress(releaseId: 42, episode: 2, voice: 'a');
      await _selectSettingsSection(tester, 'библиотека');

      void expectCount(String label, String value) {
        final row = find
            .ancestor(of: find.text(label), matching: find.byType(Row))
            .first;
        expect(
          find.descendant(of: row, matching: find.text(value)),
          findsOneWidget,
          reason: label,
        );
      }

      expectCount('записей аниме', '3');
      expectCount('аниме с прогрессом', '2');
      expectCount('просмотрено серий', '1');
      library.saveProgress(releaseId: 21, episode: 6, voice: 'b');
      await tester.pumpAndSettle();
      expectCount('просмотрено серий', '2');

      expect(find.byKey(const ValueKey('backup-export')), findsOneWidget);
      expect(find.byKey(const ValueKey('backup-import')), findsOneWidget);
      expect(find.byKey(const ValueKey('config-export')), findsNothing);
      final files = find.text('файлы библиотеки');
      await tester.ensureVisible(files);
      await tester.tap(files);
      await tester.pumpAndSettle();
      expect(find.text('папка библиотеки'), findsOneWidget);
      expect(find.text('хранилище браузера/library/anime'), findsOneWidget);
      expect(find.byTooltip('открыть папку: папка библиотеки'), findsNothing);

      await _selectSettingsSection(tester, 'данные');
      expect(find.byKey(const ValueKey('backup-export')), findsNothing);
      expect(find.text('пакеты источников'), findsNothing);
      expect(find.byKey(const ValueKey('config-export')), findsOneWidget);
      expect(find.byKey(const ValueKey('config-import')), findsOneWidget);
    },
  );

  testWidgets(
    'sources show manifest details and reset frequency independently of progress',
    (tester) async {
      final services = await _pumpSettings(
        tester,
        const Size(360, 800),
        useFiles: true,
      );
      final library = tester
          .element(find.byType(SettingsScreen))
          .read<LibraryStore>();
      library.saveProgress(releaseId: 21, episode: 64, voice: 'kodik_42');
      await tester.runAsync(
        () => services.settingsStore.setSourceUsage({'kodik': 5}),
      );
      await _selectSettingsSection(tester, 'источники');
      expect(find.text('пакетов: 1 · видеобиблиотек: 8'), findsOneWidget);
      final package = find.byKey(const ValueKey('source-package-anishka'));
      await tester.ensureVisible(package);
      await tester.tap(package);
      await tester.pumpAndSettle();
      expect(find.textContaining('kodik.js · выборов: 5'), findsOneWidget);
      expect(find.textContaining('kodik-api.com'), findsOneWidget);
      expect(find.text('встроенный модуль'), findsNWidgets(8));
      expect(find.text('удалить источник'), findsNothing);
      final reset = find.text('сбросить статистику');
      await tester.ensureVisible(reset);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(services.sourceUsage, isEmpty);
      expect(find.textContaining('kodik.js · выборов: 0'), findsOneWidget);
      expect(library.progressFor(21)?.voice, 'kodik_42');
      expect(library.progressFor(21)?.episode, 64);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'imported module trust updates in place and only imported modules have removal',
    (tester) async {
      final services = await _pumpSettings(tester, const Size(1280, 900));
      final module = SourceModule(
        id: 'example',
        displayName: 'Дополнительный источник',
        version: '2',
        hosts: ['example.org'],
        script: 'module.exports = {};',
      );
      final store = services.modules;
      await store.install(module);
      await _selectSettingsSection(tester, 'источники');
      expect(find.text('пакетов: 1 · видеобиблиотек: 1'), findsOneWidget);
      final package = find.byKey(const ValueKey('source-package-example'));
      await tester.ensureVisible(package);
      await tester.tap(package);
      await tester.pumpAndSettle();
      expect(find.text('нужно разрешение на запуск'), findsOneWidget);
      await store.saveTrust(module, false);
      await tester.pumpAndSettle();
      expect(find.text('запуск запрещён'), findsOneWidget);
      final remove = find.text('удалить источник');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text('пакетов: 0 · видеобиблиотек: 0'), findsOneWidget);
      expect(store.importedModules, isEmpty);
      expect(store.trustStatus(module), SourceModuleTrust.undecided);
    },
    skip: !sourceModuleRuntimeSupported,
  );

  testWidgets('theme selection uses a quiet border and icon-only actions', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(1280, 900));
    await tester.tap(find.byKey(const ValueKey('settings-tab-темы')));
    await tester.pumpAndSettle();

    expect(find.byTooltip('клонировать выбранную'), findsOneWidget);
    expect(find.byTooltip('экспортировать выбранную'), findsOneWidget);
    expect(find.byTooltip('сбросить тему'), findsOneWidget);
    expect(find.byTooltip('удалить выбранную тему'), findsNothing);
    expect(find.byTooltip('действия с темой'), findsNothing);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, AppIcons.arrowCounterClockwise),
          )
          .onPressed,
      isNull,
    );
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
    expect(find.text('папка библиотеки'), findsNothing);
    expect(find.byTooltip('скопировать путь: настройки'), findsNothing);
    expect(find.byTooltip('открыть папку: настройки'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected custom theme can be removed from settings', (
    tester,
  ) async {
    await _pumpSettings(tester, const Size(1280, 900));
    final settings = Provider.of<AppSettingsStore>(
      tester.element(find.byType(SettingsScreen)),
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

    await tester.ensureVisible(find.byTooltip('удалить выбранную тему'));
    await tester.tap(find.byTooltip('удалить выбранную тему'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('удалить').last);
    await tester.pumpAndSettle();

    expect(settings.themes.any((item) => item.id == theme.id), isFalse);
    expect(settings.themeId, AppThemeDefinition.graphite.id);
  });

  testWidgets('settings scrollbar drags immediately after opening on Linux', (
    tester,
  ) async {
    await _pumpSettings(
      tester,
      const Size(1280, 520),
      platform: TargetPlatform.linux,
    );

    final position = Scrollable.of(
      tester.element(find.text('вид каталога')),
      axis: Axis.vertical,
    ).position;
    expect(position.pixels, 0);
    expect(position.maxScrollExtent, greaterThan(0));

    final thumb = find.byKey(const ValueKey('page-scrollbar-thumb'));
    await tester.dragFrom(
      tester.getCenter(thumb),
      const Offset(0, 80),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    expect(position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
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
    expect(position.maxScrollExtent - start, greaterThan(159));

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
    expect(position.pixels, allOf(greaterThan(start), lessThan(start + 159)));
    await tester.pumpAndSettle();
    expect(position.pixels, start + 159);
  }, skip: kIsWeb);

  for (final width in [360.0, 1280.0]) {
    testWidgets('theme editor clones and edits a theme at $width px', (
      tester,
    ) async {
      await _pumpSettings(tester, Size(width, 900));
      final settings = Provider.of<AppSettingsStore>(
        tester.element(find.byType(SettingsScreen)),
        listen: false,
      );
      await _selectSettingsSection(tester, 'темы');
      await tester.ensureVisible(find.byTooltip('клонировать выбранную'));
      await tester.tap(find.byTooltip('клонировать выбранную'));
      await tester.pumpAndSettle();
      expect(find.byType(ThemeEditor), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ThemeEditor),
          matching: find.byType(AppBackButton),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('закрыть редактор'), findsNothing);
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
    expect(find.text('язык аудиодорожки'), findsNothing);
    expect(find.text('разделы настроек'), findsNothing);
  });

  testWidgets(
    'invalid editor colors cannot save and cancel restores live preview',
    (tester) async {
      await _pumpSettings(tester, const Size(1280, 900));
      final settings = Provider.of<AppSettingsStore>(
        tester.element(find.byType(SettingsScreen)),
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
      await tester.tap(
        find.descendant(
          of: find.byType(ThemeEditor),
          matching: find.byTooltip('назад'),
        ),
      );
      await tester.pumpAndSettle();
      expect(settings.themePalette.colors, ThemePalette.defaultPalette.colors);
      expect(settings.themes.where((theme) => !theme.builtIn), isEmpty);
    },
  );

  testWidgets('scale choices preview the size of each setting', (tester) async {
    await _pumpSettings(tester, const Size(1280, 1100));

    ChoiceChip choice<T>(T value) => tester.widget<ChoiceChip>(
      find.descendant(
        of: find.byKey(ValueKey('appearance-scale-${T.toString()}-$value')),
        matching: find.byType(ChoiceChip),
      ),
    );

    final textSizes = [
      for (final size in AppTextSize.values) choice(size).labelStyle!.fontSize!,
    ];
    expect(textSizes[0], lessThan(textSizes[1]));
    expect(textSizes[1], lessThan(textSizes[2]));
    final iconSizes = [
      for (final size in AppIconSize.values)
        ((choice(size).label as Row).children.first as Icon).size!,
    ];
    expect(iconSizes[0], lessThan(iconSizes[1]));
    expect(iconSizes[1], lessThan(iconSizes[2]));
    final cardSizes = [
      for (final size in AnimeCardSize.values)
        ((choice(size).label as Row).children.first as Container)
            .constraints!
            .maxHeight,
    ];
    expect(cardSizes[0], lessThan(cardSizes[1]));
    expect(cardSizes[1], lessThan(cardSizes[2]));
    final densityPadding = [
      for (final density in InterfaceDensity.values)
        (choice(density).padding! as EdgeInsets).vertical,
    ];
    expect(densityPadding[0], lessThan(densityPadding[1]));
    expect(densityPadding[1], lessThan(densityPadding[2]));
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('custom theme actions fit with large text at $width px', (
      tester,
    ) async {
      await _pumpSettings(tester, Size(width, 900), textScale: 1.6);
      final settings = Provider.of<AppSettingsStore>(
        tester.element(find.byType(SettingsScreen)),
        listen: false,
      );
      await _selectSettingsSection(tester, 'темы');
      await tester.runAsync(
        () => settings.importCssTheme(
          name: 'проверка действий',
          css: ThemePalette.forest.toCss(),
        ),
      );
      await tester.pumpAndSettle();
      for (final tooltip in [
        'клонировать выбранную',
        'экспортировать выбранную',
        'сбросить тему',
        'удалить выбранную тему',
      ]) {
        final action = find.byTooltip(tooltip);
        expect(action, findsOneWidget);
        await tester.ensureVisible(action);
        final rect = tester.getRect(action);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(width));
      }
      await tester.ensureVisible(find.text('редактировать тему'));
      await tester.tap(find.text('редактировать тему'));
      await tester.pumpAndSettle();
      final back = find.descendant(
        of: find.byType(ThemeEditor),
        matching: find.byTooltip('назад'),
      );
      expect(back, findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byType(ThemeEditor), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final entry in [
    ('/home/user/темы приложения', true, '/home/user/темы приложения/'),
    ('/home/user/анишка/config.json.bak', false, '/home/user/анишка/'),
  ]) {
    testWidgets('file path opens its containing folder: ${entry.$1}', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      MethodCall? launched;
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        launched = call;
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsFilePath(
              label: 'путь',
              path: entry.$1,
              isDirectory: entry.$2,
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('открыть папку: путь'));
      await tester.pumpAndSettle();
      expect(launched!.method, 'launch');
      expect(
        Uri.parse((launched!.arguments as Map)['url'] as String).toFilePath(),
        entry.$3,
      );
      expect(find.text('путь скопирован'), findsNothing);
    });
  }

  testWidgets('folder opening failures show a useful message', (tester) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => false,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SettingsFilePath(
            label: 'папка тем',
            path: '/missing/themes',
            isDirectory: true,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('открыть папку: папка тем'));
    await tester.pumpAndSettle();
    expect(find.text('не удалось открыть папку'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<_Services> _pumpSettings(
  WidgetTester tester,
  Size size, {
  TargetPlatform? platform,
  bool useFiles = false,
  double textScale = 1,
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
  final modules =
      storage?.sourceModules ?? SourceModuleStore(BrowserAppDataFiles(prefs));
  if (storage == null) await modules.initialize();
  final services = _Services(prefs, config: storage?.config, modules: modules);
  final library = storage?.library ?? LibraryStore(prefs);
  addTearDown(library.dispose);
  if (storage != null) {
    addTearDown(storage.config.dispose);
    addTearDown(storage.themes.dispose);
  }
  addTearDown(modules.dispose);
  addTearDown(settings.dispose);
  addTearDown(playback.dispose);
  addTearDown(services.dispose);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: playback),
        ChangeNotifierProvider.value(value: library),
        ChangeNotifierProvider<AppServices>.value(value: services),
      ],
      child: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp(
          theme: buildAppTheme(
            palette: settings.themePalette,
            iconScale: settings.iconSize.scale,
            cardScale: settings.animeCardSize.scale,
            densityScale: settings.density.scale,
            visualDensity: settings.density.visualDensity,
          ).copyWith(platform: platform),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(
                textScale * settings.textSize.scale,
              ),
            ),
            child: child!,
          ),
          scrollBehavior: const AppScrollBehavior(),
          home: const SettingsScreen(),
        ),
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
  _Services(SharedPreferences prefs, {super.config, required this.modules})
    : super(prefs: prefs, sourceModules: modules);
  final SourceModuleStore modules;
  int clears = 0;
  @override
  Future<CacheStats> cacheStats() async => CacheStats.empty;
  @override
  Future<void> clearCache() async {
    clears++;
    notifyListeners();
  }
}
