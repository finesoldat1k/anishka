import 'package:anishka/ui/core/navigation/page_navigation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late GoRouter router;
  late ModalRouteStack modals;
  late PageNavigation navigation;

  setUp(() {
    modals = ModalRouteStack();
    router = GoRouter(
      initialLocation: '/a',
      observers: [modals],
      routes: [
        GoRoute(path: '/a', builder: (context, state) => const _Page('a')),
        GoRoute(path: '/b', builder: (context, state) => const _Page('b')),
        GoRoute(path: '/c', builder: (context, state) => const _Page('c')),
        GoRoute(path: '/d', builder: (context, state) => const _Page('d')),
        GoRoute(path: '/e', builder: (context, state) => const _Page('e')),
      ],
    );
    navigation = PageNavigation(router: router, modals: modals);
    addTearDown(() {
      navigation.dispose();
      router.dispose();
    });
  });

  void useLinux() {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => navigation.attach(child!),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> sideButton(WidgetTester tester, int buttons) async {
    final gesture = await tester.startGesture(
      const Offset(400, 300),
      kind: PointerDeviceKind.mouse,
      buttons: buttons,
    );
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) =>
      sideButton(tester, kBackMouseButton);
  Future<void> forward(WidgetTester tester) =>
      sideButton(tester, kForwardMouseButton);

  testWidgets('Mouse4 walks back and Mouse5 walks forward', (tester) async {
    useLinux();
    await pumpApp(tester);
    router.push('/b');
    await tester.pumpAndSettle();
    router.push('/c');
    await tester.pumpAndSettle();

    await back(tester);
    expect(_top(router), '/b');

    await back(tester);
    expect(_top(router), '/a');

    await forward(tester);
    expect(_top(router), '/b');

    await forward(tester);
    expect(_top(router), '/c');
  });

  testWidgets('side buttons do nothing at the edges of history', (
    tester,
  ) async {
    useLinux();
    await pumpApp(tester);

    await back(tester);
    expect(_top(router), '/a');

    await forward(tester);
    expect(_top(router), '/a');
  });

  testWidgets('history holds four pages and stops there', (tester) async {
    useLinux();
    await pumpApp(tester);
    for (final location in ['/b', '/c', '/d', '/e']) {
      router.push(location);
      await tester.pumpAndSettle();
    }

    await back(tester);
    expect(_top(router), '/d');
    await back(tester);
    expect(_top(router), '/c');
    await back(tester);
    expect(_top(router), '/b');

    // The buffer edge: '/a' fell out of the four-page limit.
    await back(tester);
    expect(_top(router), '/b');
  });

  testWidgets('a new page after back drops the forward branch', (tester) async {
    useLinux();
    await pumpApp(tester);
    router.push('/b');
    await tester.pumpAndSettle();
    router.push('/c');
    await tester.pumpAndSettle();

    await back(tester);
    expect(_top(router), '/b');

    router.push('/d');
    await tester.pumpAndSettle();

    await forward(tester);
    expect(_top(router), '/d');
  });

  testWidgets('the regular back button keeps working and forward survives', (
    tester,
  ) async {
    useLinux();
    await pumpApp(tester);
    router.push('/b');
    await tester.pumpAndSettle();

    router.pop();
    await tester.pumpAndSettle();
    expect(_top(router), '/a');

    await forward(tester);
    expect(_top(router), '/b');
  });

  testWidgets('going past the buffer restarts from the opened page', (
    tester,
  ) async {
    useLinux();
    await pumpApp(tester);
    for (final location in ['/b', '/c', '/d', '/e']) {
      router.push(location);
      await tester.pumpAndSettle();
    }

    // Walk the real stack down to '/a', outside the four-page buffer.
    while (router.canPop()) {
      router.pop();
      await tester.pumpAndSettle();
    }
    expect(_top(router), '/a');

    await forward(tester);
    expect(_top(router), '/a');
    await back(tester);
    expect(_top(router), '/a');
  });

  testWidgets('the forward entry restores its extra object', (tester) async {
    useLinux();
    await pumpApp(tester);
    final extra = Object();
    router.push('/b', extra: extra);
    await tester.pumpAndSettle();

    router.pop();
    await tester.pumpAndSettle();

    await forward(tester);
    expect(_top(router), '/b');
    expect(navigation.history.current?.extra, same(extra));
  });

  testWidgets('Mouse4 closes a top modal instead of going back', (
    tester,
  ) async {
    useLinux();
    await pumpApp(tester);
    router.push('/b');
    await tester.pumpAndSettle();
    await back(tester);
    expect(_top(router), '/a');

    showDialog<void>(
      context: tester.element(find.byType(_Page)),
      builder: (context) => const AlertDialog(content: Text('modal')),
    );
    await tester.pumpAndSettle();
    expect(find.text('modal'), findsOneWidget);

    await back(tester);
    expect(find.text('modal'), findsNothing);
    expect(_top(router), '/a');
    expect(navigation.history.current?.location, '/a');
  });

  testWidgets('Mouse5 leaves the page alone under a modal', (tester) async {
    useLinux();
    await pumpApp(tester);
    router.push('/b');
    await tester.pumpAndSettle();
    await back(tester);
    expect(_top(router), '/a');

    showDialog<void>(
      context: tester.element(find.byType(_Page)),
      builder: (context) => const AlertDialog(content: Text('modal')),
    );
    await tester.pumpAndSettle();

    await forward(tester);
    expect(_top(router), '/a');
    expect(find.text('modal'), findsOneWidget);
  });

  testWidgets('primary clicks never trigger page history', (tester) async {
    useLinux();
    await pumpApp(tester);
    router.push('/b');
    await tester.pumpAndSettle();

    await tester.tap(find.byType(_Page));
    await tester.pumpAndSettle();

    expect(_top(router), '/b');
  });
}

String _top(GoRouter router) {
  final config = router.routerDelegate.currentConfiguration;
  final last = config.matches.last;
  return last is ImperativeRouteMatch
      ? last.matches.uri.toString()
      : config.uri.toString();
}

class _Page extends StatelessWidget {
  const _Page(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Center(child: Text(name));
}
