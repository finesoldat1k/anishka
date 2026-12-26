import 'dart:io';
import 'dart:ui' as ui;

import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_data_files_web.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/app_storage.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/settings/settings_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Services extends AppServices {
  _Services(SharedPreferences prefs, {super.config, super.sourceModules})
    : super(prefs: prefs);
  @override
  Future<CacheStats> cacheStats() async => CacheStats.empty;
}

void main() {
  testWidgets('capture settings design', (tester) async {
    await tester.runAsync(() async {
      for (final family in ['Onest', 'Unbounded', 'Phosphor']) {
        final loader = FontLoader(family);
        if (family == 'Phosphor') {
          loader.addFont(rootBundle.load('assets/fonts/Phosphor.ttf'));
        } else {
          for (final weight in [400, 500, 600]) {
            loader.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
          }
        }
        await loader.load();
      }
    });
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = (await tester.runAsync(
      () => AppStorage.open(prefs, files: BrowserAppDataFiles(prefs)),
    ))!;
    final settings = AppSettingsStore(
      prefs,
      config: storage.config,
      themeRepository: storage.themes,
    );
    final playback = PlaybackSettingsStore(prefs, config: storage.config);
    final services = _Services(
      prefs,
      config: storage.config,
      sourceModules: storage.sourceModules,
    );
    final library = storage.library;
    addTearDown(library.dispose);
    addTearDown(storage.sourceModules.dispose);
    addTearDown(storage.config.dispose);
    addTearDown(storage.themes.dispose);
    addTearDown(settings.dispose);
    addTearDown(playback.dispose);
    addTearDown(services.dispose);
    final capture = GlobalKey();
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
          builder: (context, _) => RepaintBoundary(
            key: capture,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildAppTheme(
                palette: settings.themePalette,
                iconScale: settings.iconSize.scale,
                cardScale: settings.animeCardSize.scale,
                densityScale: settings.density.scale,
                visualDensity: settings.density.visualDensity,
              ),
              scrollBehavior: const AppScrollBehavior(),
              home: const SettingsScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> screenshot(String name) async {
      await tester.pumpAndSettle();
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        final file = File('/tmp/opencode/anishka-settings/$name.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> section(String label) async {
      final tab = find.byKey(ValueKey('settings-tab-$label'));
      if (tab.evaluate().isNotEmpty) {
        final target = find.descendant(of: tab, matching: find.text(label));
        await tester.ensureVisible(target);
        await tester.tap(target);
      } else {
        await tester.tap(
          find.byKey(const ValueKey('settings-section-selector')),
        );
        await tester.pumpAndSettle();
        final item = find.byKey(ValueKey('settings-menu-$label'));
        final list = find.byKey(const ValueKey('settings-section-list'));
        for (
          var attempt = 0;
          attempt < 8 && item.evaluate().isEmpty;
          attempt++
        ) {
          await tester.drag(list, const Offset(0, -180));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
      }
      await tester.pumpAndSettle();
    }

    await screenshot('appearance-desktop');
    await tester.ensureVisible(find.text('плотность интерфейса'));
    await screenshot('appearance-scales-desktop');
    for (final page in [
      ('темы', 'themes'),
      ('аудио', 'audio'),
      ('библиотека', 'library'),
      ('источники', 'sources'),
      ('о приложении', 'about'),
      ('данные', 'data'),
    ]) {
      await section(page.$1);
      await screenshot('${page.$2}-desktop');
      if (page.$1 == 'источники') {
        await tester.tap(find.byKey(const ValueKey('source-package-anishka')));
        await screenshot('source-package-desktop');
      }
    }
    await tester.ensureVisible(find.text('файлы приложения'));
    await tester.tap(find.text('файлы приложения'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('app-files')));
    await screenshot('data-files-desktop');
    await section('темы');
    await tester.ensureVisible(find.text('файлы тем'));
    await tester.tap(find.text('файлы тем'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('theme-files')));
    await screenshot('theme-files-desktop');
    await tester.ensureVisible(find.text('создать тему'));
    await tester.tap(find.text('создать тему'));
    await tester.pumpAndSettle();
    await screenshot('editor-desktop');
    await tester.tap(find.text('отмена').last);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await section('внешний вид');
    await screenshot('appearance-mobile');
    await tester.ensureVisible(find.text('плотность интерфейса'));
    await screenshot('appearance-scales-mobile');
    await section('темы');
    await screenshot('themes-mobile');
    await tester.runAsync(
      () => settings.importCssTheme(
        name: 'моя палитра',
        css: settings.themePalette.toCss(),
      ),
    );
    await tester.pumpAndSettle();
    await screenshot('custom-theme-mobile');
    await tester.tap(find.text('редактировать тему'));
    await tester.pumpAndSettle();
    await screenshot('editor-mobile');
    await tester.tap(find.byTooltip('назад').last);
    await tester.pumpAndSettle();
    for (final page in [
      ('библиотека', 'library'),
      ('источники', 'sources'),
      ('данные', 'data'),
      ('о приложении', 'about'),
    ]) {
      await section(page.$1);
      await screenshot('${page.$2}-mobile');
    }
  });
}
