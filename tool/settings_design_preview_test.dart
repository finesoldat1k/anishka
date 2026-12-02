import 'dart:io';
import 'dart:ui' as ui;

import 'package:anishka/core/cache/cache_service.dart';
import 'package:anishka/core/services/app_services.dart';
import 'package:anishka/core/storage/app_settings_store.dart';
import 'package:anishka/core/storage/playback_settings_store.dart';
import 'package:anishka/core/theme/app_scroll_behavior.dart';
import 'package:anishka/core/theme/app_theme.dart';
import 'package:anishka/features/about/about_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Services extends AppServices {
  _Services(SharedPreferences prefs) : super(prefs: prefs);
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
    final settings = AppSettingsStore(prefs);
    final playback = PlaybackSettingsStore(prefs);
    final services = _Services(prefs);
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
          ChangeNotifierProvider<AppServices>.value(value: services),
        ],
        child: ListenableBuilder(
          listenable: settings,
          builder: (context, _) => RepaintBoundary(
            key: capture,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildAppTheme(palette: settings.themePalette),
              scrollBehavior: const AppScrollBehavior(),
              home: const AboutScreen(),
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
      final target = find.descendant(
        of: find.byKey(ValueKey('settings-tab-$label')),
        matching: find.text(label),
      );
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await screenshot('appearance-desktop');
    for (final page in [
      ('темы', 'themes'),
      ('аудио', 'audio'),
      ('данные', 'data'),
    ]) {
      await section(page.$1);
      await screenshot('${page.$2}-desktop');
    }
    await section('темы');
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
    await section('темы');
    await screenshot('themes-mobile');
  });
}
