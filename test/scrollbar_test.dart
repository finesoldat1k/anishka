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
      AppColors.textMuted.withValues(alpha: 0.5),
    );
    expect(
      scrollbarTheme.thumbColor?.resolve(const {WidgetState.dragged}),
      AppColors.textMuted.withValues(alpha: 0.5),
    );
  });

  testWidgets('desktop scrollbar does not narrow the content viewport', (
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

    final content = tester.getRect(find.byType(Viewport));
    final bar = tester.getRect(find.byType(Scrollbar));
    final scaffold = tester.getRect(find.byType(Scaffold));
    expect(bar.right, content.right);
    expect(content.right, scaffold.right);
  });

  testWidgets('page-scoped scrollbar reaches the window edge', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    tester.view.physicalSize = const Size(600, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          body: RightEdgeScrollbarScope(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                height: 600,
                child: AppWheelScroll(child: _longList(const Key('list'))),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final content = tester.getRect(find.byType(Viewport));
    final thumb = find.byKey(const ValueKey('page-scrollbar-thumb'));
    final bar = tester.getRect(thumb);
    final viewportBeforeHover = tester.getRect(find.byType(Viewport));
    expect(content.right, 400);
    expect(bar.right, closeTo(597, 1));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: bar.center);
    await mouse.moveTo(bar.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final hoveredBar = tester.getRect(thumb);
    expect(hoveredBar.width, greaterThan(bar.width));
    expect(hoveredBar.right, closeTo(bar.right, 0.1));
    expect(tester.getRect(find.byType(Viewport)), viewportBeforeHover);
    await mouse.moveTo(const Offset(10, 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await mouse.removePointer();

    final position = _position(tester, find.byKey(const Key('list')));
    expect(position.pixels, 0);
    await tester.dragFrom(
      tester.getCenter(thumb),
      const Offset(0, 40),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
  });

  for (final platform in [
    TargetPlatform.linux,
    TargetPlatform.windows,
    TargetPlatform.macOS,
  ]) {
    for (final explicitController in [false, true]) {
      testWidgets('$platform page scrollbar drags on opening with '
          '${explicitController ? 'an explicit' : 'an inherited'} controller', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final controller = explicitController ? ScrollController() : null;
        if (controller != null) addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            scrollBehavior: const AppScrollBehavior(),
            home: Scaffold(
              body: RightEdgeScrollbarScope(
                child: Padding(
                  padding: const EdgeInsets.only(right: 120),
                  child: AppWheelScroll(
                    child: _longList(const Key('list'), controller: controller),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final position = _position(tester, find.byKey(const Key('list')));
        final thumb = find.byKey(const ValueKey('page-scrollbar-thumb'));
        final initialThumb = tester.getRect(thumb);
        final viewport = tester.getRect(find.byType(Viewport));
        expect(position.pixels, 0);
        expect(position.maxScrollExtent, greaterThan(0));
        expect(initialThumb.left, greaterThan(viewport.right));

        // The very first input is a thumb drag, without a wheel or jumpTo.
        await tester.dragFrom(
          initialThumb.center,
          const Offset(0, 80),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();

        expect(position.pixels, greaterThan(0));
        expect(tester.getRect(thumb).top, greaterThan(initialThumb.top));
        expect(tester.getRect(find.byType(Viewport)), viewport);
      });
    }
  }

  testWidgets('page scrollbar binds to a replacement list before scrolling', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final selected = ValueNotifier(false);
    addTearDown(selected.dispose);
    final first = ScrollController();
    final second = ScrollController();
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          body: RightEdgeScrollbarScope(
            child: Padding(
              padding: const EdgeInsets.only(right: 120),
              child: ValueListenableBuilder(
                valueListenable: selected,
                builder: (context, useSecond, _) => useSecond
                    ? _longList(const Key('second'), controller: second)
                    : _longList(const Key('first'), controller: first),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    selected.value = true;
    await tester.pumpAndSettle();

    expect(first.hasClients, isFalse);
    expect(second.offset, 0);
    final thumb = find.byKey(const ValueKey('page-scrollbar-thumb'));
    await tester.dragFrom(
      tester.getCenter(thumb),
      const Offset(0, 80),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    expect(second.offset, greaterThan(0));
    expect(tester.takeException(), isNull);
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

Widget _longList(Key key, {ScrollController? controller}) => ListView.builder(
  key: key,
  controller: controller,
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
