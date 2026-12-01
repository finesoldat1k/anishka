import 'package:anishka/core/theme/app_scroll_behavior.dart';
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

  testWidgets('desktop reserves a right gutter for the thumb', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(body: _longList(Key('list'))),
      ),
    );
    await tester.pumpAndSettle();

    // The thumb track (8 px thumb + 2 px margin) must sit on empty gutter,
    // never over the list content.
    final content = tester.getRect(find.byType(Viewport));
    final bar = tester.getRect(find.byType(Scrollbar));
    expect(bar.right - content.right, 10);
  });

  testWidgets('mobile content stays full width', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(body: _longList(Key('list'))),
      ),
    );
    await tester.pumpAndSettle();

    final content = tester.getRect(find.byType(Viewport));
    final bar = tester.getRect(find.byType(Scrollbar));
    expect(content.right, bar.right);
  });

  testWidgets('mobile shows its thumb only while scrolling', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(body: _longList(Key('list'))),
      ),
    );
    await tester.pumpAndSettle();

    final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(bar.thumbVisibility, isNull);
    expect(bar.interactive, isNull);
  });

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
