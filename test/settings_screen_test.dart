import 'package:anishka/core/services/app_services.dart';
import 'package:anishka/core/cache/cache_service.dart';
import 'package:anishka/core/storage/app_settings_store.dart';
import 'package:anishka/core/storage/playback_settings_store.dart';
import 'package:anishka/core/theme/app_theme.dart';
import 'package:anishka/features/about/about_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final width in [360.0, 1280.0]) {
    testWidgets('settings sections fit a $width px viewport', (tester) async {
      tester.view.physicalSize = Size(width, 900);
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
          child: MaterialApp(theme: buildAppTheme(), home: const AboutScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Tab), findsNWidgets(5));
      expect(find.text('вид каталога'), findsOneWidget);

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
