import 'dart:async';

import 'package:anishka/ui/core/navigation/app_transition_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final kind in AppTransitionKind.values) {
    testWidgets('$kind enters smoothly and reverses on back', (tester) async {
      final router = _router();
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      final origin = tester.getRect(find.byKey(const ValueKey('origin')));
      final destination = find.byKey(ValueKey(kind));
      unawaited(router.push('/${kind.name}'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      _expectMotion(tester.getRect(destination), origin, kind);
      expect(
        tester
            .widgetList<FadeTransition>(
              find.ancestor(
                of: destination,
                matching: find.byType(FadeTransition),
              ),
            )
            .any((fade) => fade.opacity.value > 0 && fade.opacity.value < 1),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(destination), origin);
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      _expectMotion(tester.getRect(destination), origin, kind);
      await tester.pumpAndSettle();
      expect(destination, findsNothing);
      expect(find.byKey(const ValueKey('origin')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final accessibleNavigation in [false, true]) {
    testWidgets(
      'reduced motion skips every route effect, accessibleNavigation=$accessibleNavigation',
      (tester) async {
        final router = _router();
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: !accessibleNavigation,
                accessibleNavigation: accessibleNavigation,
              ),
              child: child!,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final origin = tester.getRect(find.byKey(const ValueKey('origin')));
        for (final kind in AppTransitionKind.values) {
          final destination = find.byKey(ValueKey(kind));
          unawaited(router.push('/${kind.name}'));
          await tester.pump();
          await tester.pump();
          expect(tester.getRect(destination), origin);
          final route = ModalRoute.of(tester.element(destination))!;
          final page = route.settings as AppTransitionPage<void>;
          expect(page.transitionDuration, Duration.zero);
          expect(page.reverseTransitionDuration, Duration.zero);
          expect(route.animation!.isCompleted, isTrue);
          router.pop();
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a transition can be reversed before it finishes', (
    tester,
  ) async {
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    for (final kind in [
      AppTransitionKind.details,
      AppTransitionKind.settings,
      AppTransitionKind.drillIn,
      AppTransitionKind.search,
    ]) {
      unawaited(router.push('/${kind.name}'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('origin')), findsOneWidget);
    expect(router.canPop(), isFalse);
    expect(tester.takeException(), isNull);
  });
}

void _expectMotion(Rect actual, Rect origin, AppTransitionKind kind) {
  switch (kind) {
    case AppTransitionKind.details:
      expect(actual.width, lessThan(origin.width));
      expect(actual.height, lessThan(origin.height));
    case AppTransitionKind.drillIn:
      expect(actual.left, greaterThan(origin.left));
      expect(actual.top, origin.top);
      expect(actual.size, origin.size);
    case AppTransitionKind.collection:
      expect(actual.top, greaterThan(origin.top));
      expect(actual.left, origin.left);
      expect(actual.size, origin.size);
    case AppTransitionKind.settings:
      expect(actual.top, greaterThan(origin.top));
      expect(actual.width, lessThan(origin.width));
    case AppTransitionKind.fade:
    case AppTransitionKind.search:
    case AppTransitionKind.playback:
      expect(actual, origin);
  }
}

GoRouter _router() => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      pageBuilder: (context, state) => AppTransitionPage<void>(
        context: context,
        state: state,
        kind: AppTransitionKind.fade,
        child: const SizedBox.expand(key: ValueKey('origin')),
      ),
    ),
    for (final kind in AppTransitionKind.values)
      GoRoute(
        path: '/${kind.name}',
        pageBuilder: (context, state) => AppTransitionPage<void>(
          context: context,
          state: state,
          kind: kind,
          child: SizedBox.expand(key: ValueKey(kind)),
        ),
      ),
  ],
);
