import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/discord/discord_presence_service.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DiscordPresenceService service;
  late DiscordRouteObserver observer;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service = DiscordPresenceService(
      await SharedPreferences.getInstance(),
      supported: false,
    );
    observer = DiscordRouteObserver();
  });
  tearDown(() {
    service.dispose();
    observer.dispose();
  });

  const examining = DiscordActivity(
    details: 'Рассматривает аниме',
    state: 'Фрирен',
  );
  const updated = DiscordActivity(
    details: 'Рассматривает аниме',
    state: 'Новое название',
  );
  final watching = DiscordActivity.playback(title: 'Фрирен', episode: 1);

  Widget providers(Widget child) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: service),
      InheritedProvider<DiscordRouteObserver>.value(value: observer),
    ],
    child: child,
  );

  testWidgets(
    'hidden page updates cannot replace the player; back restores metadata',
    (tester) async {
      final title = ValueNotifier(examining);
      addTearDown(title.dispose);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        providers(
          MaterialApp(
            navigatorKey: navigator,
            navigatorObservers: [observer],
            home: DiscordPresencePage(
              activity: DiscordActivity.forRoute(
                Uri.parse('/anime/shikimori/52991'),
              ),
              child: ValueListenableBuilder<DiscordActivity>(
                valueListenable: title,
                builder: (context, activity, _) => DiscordActivityScope(
                  activity: activity,
                  child: const Scaffold(body: Text('details')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(service.activity, examining);
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => DiscordPresencePage(
            activity: watching,
            child: const Scaffold(body: Text('player')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(service.activity, watching);
      title.value = updated;
      await tester.pumpAndSettle();
      expect(service.activity, watching);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(service.activity, updated);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('initial nested route stack only publishes its top page', (
    tester,
  ) async {
    final hidden = ValueNotifier(examining);
    addTearDown(hidden.dispose);
    await tester.pumpWidget(
      providers(
        MaterialApp(
          navigatorObservers: [observer],
          routes: {'/': (_) => const SizedBox.shrink()},
          onGenerateInitialRoutes: (_) => [
            MaterialPageRoute<void>(
              builder: (_) => DiscordPresencePage(
                activity: examining,
                child: ValueListenableBuilder<DiscordActivity>(
                  valueListenable: hidden,
                  builder: (_, value, _) => DiscordActivityScope(
                    activity: value,
                    child: const Text('hidden'),
                  ),
                ),
              ),
            ),
            PageRouteBuilder<void>(
              opaque: false,
              pageBuilder: (_, _, _) => DiscordPresencePage(
                activity: watching,
                child: const Scaffold(body: Text('active player')),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    hidden.value = updated;
    await tester.pumpAndSettle();
    expect(service.activity, watching);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dialogs keep the page active and do not reset elapsed time', (
    tester,
  ) async {
    late BuildContext pageContext;
    final activity = ValueNotifier(watching);
    addTearDown(activity.dispose);
    final started = service.startedAt;
    await tester.pumpWidget(
      providers(
        MaterialApp(
          theme: buildAppTheme(),
          navigatorObservers: [observer],
          home: DiscordPresencePage(
            activity: watching,
            child: Builder(
              builder: (context) {
                pageContext = context;
                return ValueListenableBuilder<DiscordActivity>(
                  valueListenable: activity,
                  builder: (_, value, _) => DiscordActivityScope(
                    activity: value,
                    child: const Scaffold(body: Text('player')),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    showDialog<void>(
      context: pageContext,
      builder: (_) => const AlertDialog(title: Text('quality')),
    );
    await tester.pumpAndSettle();
    final paused = DiscordActivity.playback(
      title: 'Фрирен',
      episode: 1,
      paused: true,
    );
    activity.value = paused;
    await tester.pumpAndSettle();
    expect(service.activity, paused);
    Navigator.of(pageContext).pop();
    await tester.pumpAndSettle();
    expect(service.activity, paused);
    expect(service.startedAt, started);
    expect(tester.takeException(), isNull);
  });
}
