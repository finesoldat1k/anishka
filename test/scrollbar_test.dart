import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('desktop scrollbar drags only its own overflowing list', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: const Scaffold(body: _TwoLongLists()),
      ),
    );
    await tester.pumpAndSettle();

    final first = find.byKey(const Key('first-list'));
    final second = find.byKey(const Key('second-list'));
    final firstBar = find.descendant(
      of: first,
      matching: find.byType(Scrollbar),
    );
    expect(firstBar, findsOneWidget);

    final firstPosition = _position(tester, first);
    final secondPosition = _position(tester, second);
    final midpoint = firstPosition.maxScrollExtent / 2;
    expect(midpoint, greaterThan(0));
    firstPosition.jumpTo(midpoint);
    await tester.pumpAndSettle();

    final rect = tester.getRect(firstBar);
    await tester.dragFrom(
      Offset(rect.right - 4, rect.center.dy),
      const Offset(0, 60),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    expect(firstPosition.pixels, greaterThan(midpoint));
    expect(secondPosition.pixels, 0);
  });

  testWidgets('desktop keeps its thumb visible and draggable', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(body: _longList(Key('list'))),
      ),
    );
    await tester.pumpAndSettle();

    final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(bar.thumbVisibility, isTrue);
    expect(bar.interactive, isTrue);
  });

  testWidgets('desktop scrollbar uses a slim rounded themed thumb', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(body: _longList(Key('list'))),
      ),
    );
    await tester.pumpAndSettle();

    final scrollbarTheme = ScrollbarTheme.of(
      tester.element(find.byType(Scrollbar)),
    );
    expect(scrollbarTheme.radius, const Radius.circular(8));
    expect(scrollbarTheme.crossAxisMargin, 3);
    expect(scrollbarTheme.mainAxisMargin, 12);
    expect(scrollbarTheme.thickness?.resolve(const <WidgetState>{}), 5);
    expect(scrollbarTheme.thickness?.resolve(const {WidgetState.hovered}), 7);
    expect(
      scrollbarTheme.thumbColor?.resolve(const <WidgetState>{}),
      AppColors.surface.withValues(alpha: 0.8),
    );
    expect(
      scrollbarTheme.thumbColor?.resolve(const {WidgetState.dragged}),
      AppColors.surface.withValues(alpha: 0.8),
    );
  });

  testWidgets('desktop keeps a wide gap between content and thumb', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(body: _longList(Key('list'))),
      ),
    );
    await tester.pumpAndSettle();

    // The 32 px right gutter leaves a clear visual gap before the thumb.
    final content = tester.getRect(find.byType(Viewport));
    final bar = tester.getRect(find.byType(Scrollbar));
    expect(bar.right - content.right, 32);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('$platform hides the scrollbar and keeps touch scrolling', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const AppScrollBehavior(),
          home: Scaffold(body: _longList(const Key('list'))),
        ),
      );
      await tester.pumpAndSettle();

      final content = tester.getRect(find.byType(Viewport));
      final scaffold = tester.getRect(find.byType(Scaffold));
      expect(find.byType(Scrollbar), findsNothing);
      expect(content.right, scaffold.right);

      final position = _position(tester, find.byKey(const Key('list')));
      await tester.drag(find.byKey(const Key('list')), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(0));
    });
  }

  testWidgets('a short list has no draggable thumb', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(body: _shortList()),
      ),
    );
    await tester.pumpAndSettle();

    final position = _position(tester, find.byKey(const Key('short-list')));
    expect(position.maxScrollExtent, 0);

    final rect = tester.getRect(find.byType(Scrollbar));
    await tester.dragFrom(
      Offset(rect.right - 4, rect.center.dy),
      const Offset(0, 60),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(position.pixels, 0);
  });

  testWidgets('a horizontal rail has no scrollbar', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          body: SizedBox(
            height: 120,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 60,
              itemBuilder: (context, index) =>
                  SizedBox(width: 80, child: Text('$index')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Scrollbar), findsNothing);
  });
}

ScrollPosition _position(WidgetTester tester, Finder list) => tester
    .state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)),
    )
    .position;

Widget _longList(Key key) => ListView.builder(
  key: key,
  itemCount: 60,
  itemBuilder: (context, index) => SizedBox(height: 48, child: Text('$index')),
);

Widget _shortList() => ListView(
  key: const Key('short-list'),
  children: const [
    SizedBox(height: 40, child: Text('one')),
    SizedBox(height: 40, child: Text('two')),
  ],
);

class _TwoLongLists extends StatelessWidget {
  const _TwoLongLists();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(child: _longList(const Key('first-list'))),
      Expanded(child: _longList(const Key('second-list'))),
    ],
  );
}
