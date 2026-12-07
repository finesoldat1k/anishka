import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _point = Offset(200, 150);

void main() {
  for (final platform in [TargetPlatform.linux, TargetPlatform.windows]) {
    testWidgets('$platform mouse notches add to one animated target', (
      tester,
    ) async {
      final controller = _controller();
      await _pumpApp(tester, _longScroll(controller), platform: platform);

      await _wheel(tester, 53);
      expect(controller.offset, 0);
      expect(controller.position.userScrollDirection, ScrollDirection.reverse);
      await _nextFrame(tester);
      final firstFrame = controller.offset;
      expect(firstFrame, allOf(greaterThan(0), lessThan(159)));

      await _wheel(tester, 27);
      await _wheel(tester, 40);
      expect(controller.offset, firstFrame);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(controller.offset, 360);
      await tester.pumpAndSettle();
      expect(controller.offset, 360);
      expect(controller.position.userScrollDirection, ScrollDirection.idle);
    }, skip: kIsWeb);
  }

  testWidgets('an opposite notch retargets from the live offset', (
    tester,
  ) async {
    final controller = _controller(200);
    await _pumpApp(tester, _longScroll(controller));
    await _wheel(tester, 100);
    await _nextFrame(tester);
    final live = controller.offset;
    expect(live, allOf(greaterThan(200), lessThan(500)));

    await _wheel(tester, -45);
    expect(controller.offset, live);
    expect(controller.position.userScrollDirection, ScrollDirection.forward);
    await _nextFrame(tester);
    expect(controller.offset, lessThan(live));
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(live - 135, 0.0001));
  }, skip: kIsWeb);

  for (final shifted in [false, true]) {
    testWidgets(
      'an opposite notch at the edge stops a pending wheel${shifted ? ' with axes flipped' : ''}',
      (tester) async {
        final page = _controller(60);
        final inner = _controller();
        await _pumpApp(tester, _nestedPage(page, inner: inner));

        await _wheel(tester, 60);
        expect(inner.offset, 0);
        if (shifted) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await _wheel(tester, 0, dx: -45);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        } else {
          await _wheel(tester, -45);
        }
        expect(inner.offset, 0);
        expect(page.offset, 60);
        await tester.pumpAndSettle();
        expect(inner.offset, 0);
        expect(page.offset, 60);
      },
      skip: kIsWeb,
    );
  }

  for (final replacePosition in [false, true]) {
    testWidgets(
      'a wheel stops at a shrinking extent${replacePosition ? ' after position absorption' : ''}',
      (tester) async {
        const edge = 160.0;
        final controller = _controller();
        await _pumpApp(tester, _bouncingScroll(controller));
        final previous = controller.position;
        final viewport = previous.viewportDimension;
        expect(previous.maxScrollExtent, greaterThan(300));

        await _wheel(tester, 100);
        await _nextFrame(tester);
        final live = controller.offset;
        expect(live, allOf(greaterThan(0), lessThan(edge)));

        await _pumpApp(
          tester,
          _bouncingScroll(
            controller,
            height: viewport + edge,
            decelerationRate: replacePosition
                ? ScrollDecelerationRate.fast
                : ScrollDecelerationRate.normal,
          ),
        );
        final position = controller.position;
        expect(
          position,
          replacePosition ? isNot(same(previous)) : same(previous),
        );
        expect(position.viewportDimension, viewport);
        expect(position.maxScrollExtent, edge);
        expect(position.pixels, live);

        for (var frame = 0; frame < 7; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(controller.offset, lessThanOrEqualTo(edge));
        }
        await tester.pumpAndSettle();
        expect(controller.offset, edge);
        expect(position.userScrollDirection, ScrollDirection.idle);
      },
      skip: kIsWeb,
    );
  }

  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.trackpad]) {
    testWidgets('$kind drag updates the offset without wheel animation', (
      tester,
    ) async {
      final controller = _controller(200);
      await _pumpApp(tester, _longScroll(controller));

      await _wheel(tester, 70);
      final gesture = await tester.startGesture(_point, kind: kind);
      // TestGesture.moveBy emits PointerPanZoomUpdateEvent for a trackpad.
      await gesture.moveBy(const Offset(0, -45));
      final before = controller.offset;
      await gesture.moveBy(const Offset(0, -30));
      expect(controller.offset, before + 30);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller.offset, before + 30);
    }, skip: kIsWeb);
  }

  testWidgets('a canceled wheel does not accelerate a bouncing touch fling', (
    tester,
  ) async {
    final controller = _controller(200);
    await _pumpApp(tester, _bouncingScroll(controller));

    Future<double> flingTravel() async {
      await tester.flingFrom(_point, const Offset(0, -80), 1000);
      final release = controller.offset;
      await _nextFrame(tester);
      return controller.offset - release;
    }

    await _wheel(tester, 70);
    await _nextFrame(tester);
    final live = controller.offset;
    expect(live, allOf(greaterThan(200), lessThan(410)));
    final afterWheel = await flingTravel();

    controller.jumpTo(live);
    await tester.pumpAndSettle();
    final withoutWheel = await flingTravel();
    await tester.pumpAndSettle();
    expect(withoutWheel, greaterThan(0));
    expect(afterWheel, closeTo(withoutWheel, 0.0001));
  }, skip: kIsWeb);

  testWidgets('a driven wheel does not hide its children from hit testing', (
    tester,
  ) async {
    var taps = 0;
    final controller = _controller();
    await _pumpApp(
      tester,
      SingleChildScrollView(
        controller: controller,
        child: SizedBox(
          height: 1600,
          width: double.infinity,
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 200),
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('item'),
              ),
            ),
          ),
        ),
      ),
    );

    await _wheel(tester, 60);
    await _nextFrame(tester);
    expect(controller.offset, allOf(greaterThan(0), lessThan(180)));
    await tester.tap(find.text('item'));
    expect(taps, 1);
  }, skip: kIsWeb);

  testWidgets('a jump replaces the wheel activity and discards its target', (
    tester,
  ) async {
    final controller = _controller();
    await _pumpApp(tester, _longScroll(controller));
    await _wheel(tester, 100);
    await _nextFrame(tester);
    expect(controller.offset, allOf(greaterThan(0), lessThan(300)));

    controller.jumpTo(260);
    expect(controller.offset, 260);
    await tester.pumpAndSettle();
    expect(controller.offset, 260);
    await _wheel(tester, 40);
    await tester.pumpAndSettle();
    expect(controller.offset, 380);
  }, skip: kIsWeb);

  testWidgets('a scroll inertia cancel signal stops the wheel in place', (
    tester,
  ) async {
    final controller = _controller();
    await _pumpApp(tester, _longScroll(controller));
    await _wheel(tester, 100);
    await _nextFrame(tester);
    final live = controller.offset;
    expect(live, allOf(greaterThan(0), lessThan(300)));

    await tester.sendEventToBinding(
      const PointerScrollInertiaCancelEvent(position: _point),
    );
    await tester.pumpAndSettle();
    expect(controller.offset, live);
  }, skip: kIsWeb);

  for (final disabled in [false, true]) {
    testWidgets(
      'an ${disabled ? 'offset-disabled' : 'idle bounded'} inner list yields',
      (tester) async {
        final page = _controller();
        final inner = _controller();
        await _pumpApp(
          tester,
          _nestedPage(
            page,
            inner: inner,
            innerPhysics: disabled
                ? const NeverScrollableScrollPhysics()
                : null,
          ),
        );
        if (!disabled) inner.jumpTo(inner.position.maxScrollExtent);
        await tester.pump();
        final start = inner.offset;

        await _wheel(tester, 60);
        expect(page.offset, 0);
        await tester.pumpAndSettle();
        expect(page.offset, 180);
        expect(inner.offset, start);
      },
      skip: kIsWeb,
    );
  }

  testWidgets(
    'a non-mouse signal replaces an unconsumed mouse classification',
    (tester) async {
      final page = _controller();
      final inner = _controller();
      await _pumpApp(tester, _nestedPage(page, inner: inner));
      final edge = inner.position.maxScrollExtent;
      inner.jumpTo(edge);
      await tester.pump();

      // Dispatch in one batch, before the losing inner position's cleanup runs.
      tester.binding.handlePointerEvent(
        _signal(const Offset(0, 60), PointerDeviceKind.mouse),
      );
      tester.binding.handlePointerEvent(
        _signal(const Offset(0, -30), PointerDeviceKind.trackpad),
      );
      expect(inner.offset, edge - 30);
      expect(page.offset, 0);
      await tester.pumpAndSettle();
      expect(inner.offset, edge - 30);
      expect(page.offset, 180);
    },
    skip: kIsWeb,
  );

  testWidgets('a lost wheel signal does not mark later programmatic scrolls', (
    tester,
  ) async {
    final page = _controller();
    final inner = _controller();
    await _pumpApp(tester, _nestedPage(page, inner: inner));
    final edge = inner.position.maxScrollExtent;
    inner.jumpTo(edge);
    await tester.pump();

    await _wheel(tester, 60);
    inner.position.pointerScroll(-25);
    expect(inner.offset, edge - 25);
    await tester.pumpAndSettle();
    expect(page.offset, 180);
    expect(inner.offset, edge - 25);
  }, skip: kIsWeb);

  testWidgets('a reversed rail animates mouse input and owns its edge', (
    tester,
  ) async {
    final page = _controller();
    await _pumpApp(tester, _nestedPage(page, horizontal: true, reverse: true));
    final rail = _implicitPosition(tester, Axis.horizontal);
    rail.jumpTo(400);
    await tester.pump();

    await _wheel(tester, 60);
    expect(rail.pixels, 400);
    await _nextFrame(tester);
    expect(rail.pixels, allOf(greaterThan(220), lessThan(400)));
    await _wheel(tester, 55);
    await tester.pumpAndSettle();
    expect(rail.pixels, 55);
    expect(page.offset, 0);

    await _wheel(tester, 0, dx: 10);
    expect(rail.pixels, 55);
    await tester.pumpAndSettle();
    expect(rail.pixels, 25);
    await _wheel(tester, 53);
    await _wheel(tester, 53);
    await tester.pumpAndSettle();
    expect(rail.pixels, 0);

    await _wheel(tester, 60);
    await tester.pumpAndSettle();
    expect(rail.pixels, 0);
    expect(page.offset, 0);
  }, skip: kIsWeb);

  testWidgets('a rail without overflow lets the page animate', (tester) async {
    final page = _controller();
    await _pumpApp(
      tester,
      _nestedPage(page, horizontal: true, overflow: false),
    );
    final rail = _implicitPosition(tester, Axis.horizontal);
    expect(rail.maxScrollExtent, rail.minScrollExtent);

    await _wheel(tester, 60);
    expect(page.offset, 0);
    await tester.pumpAndSettle();
    expect(page.offset, 180);
    expect(rail.pixels, 0);
  }, skip: kIsWeb);

  testWidgets('Android keeps the stock mouse wheel response', (tester) async {
    await _expectImmediate(tester, TargetPlatform.android);
  });

  testWidgets('Web keeps the stock wheel response under a Windows theme', (
    tester,
  ) async {
    await _expectImmediate(tester, TargetPlatform.windows);
  }, skip: !kIsWeb);
}

AppWheelScrollController _controller([double initialOffset = 0]) {
  final controller = AppWheelScrollController(
    initialScrollOffset: initialOffset,
  );
  addTearDown(controller.dispose);
  return controller;
}

Future<void> _pumpApp(
  WidgetTester tester,
  Widget child, {
  TargetPlatform platform = TargetPlatform.linux,
}) => tester.pumpWidget(
  MaterialApp(
    theme: ThemeData(platform: platform),
    scrollBehavior: const AppScrollBehavior(),
    home: Scaffold(body: child),
  ),
);

Widget _longScroll([ScrollController? controller]) => SingleChildScrollView(
  controller: controller,
  physics: const ClampingScrollPhysics(),
  child: const SizedBox(height: 1600, width: double.infinity),
);

Widget _bouncingScroll(
  ScrollController controller, {
  double height = 1600,
  ScrollDecelerationRate decelerationRate = ScrollDecelerationRate.normal,
}) => SingleChildScrollView(
  controller: controller,
  physics: BouncingScrollPhysics(decelerationRate: decelerationRate),
  child: SizedBox(height: height, width: double.infinity),
);

Widget _nestedPage(
  ScrollController page, {
  ScrollController? inner,
  ScrollPhysics? innerPhysics,
  bool horizontal = false,
  bool reverse = false,
  bool overflow = true,
}) {
  final axis = horizontal ? Axis.horizontal : Axis.vertical;
  final scroll = SingleChildScrollView(
    controller: inner,
    scrollDirection: axis,
    reverse: reverse,
    physics: innerPhysics ?? const ClampingScrollPhysics(),
    child: SizedBox(
      width: horizontal && overflow ? 1600 : 100,
      height: horizontal ? 100 : 900,
    ),
  );
  return SingleChildScrollView(
    controller: page,
    physics: const ClampingScrollPhysics(),
    child: Column(
      children: [
        const SizedBox(height: 80),
        SizedBox(
          width: double.infinity,
          height: 220,
          child: inner == null
              ? AppWheelScroll(axis: axis, child: scroll)
              : scroll,
        ),
        const SizedBox(height: 1600),
      ],
    ),
  );
}

ScrollPosition _implicitPosition(WidgetTester tester, Axis axis) => tester
    .state<ScrollableState>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            axisDirectionToAxis(widget.axisDirection) == axis,
      ),
    )
    .position;

Future<void> _expectImmediate(
  WidgetTester tester,
  TargetPlatform platform,
) async {
  final controller = _controller();
  await _pumpApp(tester, _longScroll(controller), platform: platform);
  await _wheel(tester, 53);
  expect(controller.offset, 53);
  await tester.pumpAndSettle();
  expect(controller.offset, 53);

  await _pumpApp(
    tester,
    AppWheelScroll(child: _longScroll()),
    platform: platform,
  );
  final scope = tester.element(find.byType(AppWheelScroll));
  final scroll = tester.element(find.byType(SingleChildScrollView));
  expect(
    PrimaryScrollController.maybeOf(scroll),
    same(PrimaryScrollController.maybeOf(scope)),
  );
  final position = _implicitPosition(tester, Axis.vertical);
  final start = position.pixels;
  await _wheel(tester, 53);
  expect(position.pixels, start + 53);
}

Future<void> _nextFrame(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
}

Future<void> _wheel(WidgetTester tester, double dy, {double dx = 0}) =>
    tester.sendEventToBinding(_signal(Offset(dx, dy), PointerDeviceKind.mouse));

PointerScrollEvent _signal(Offset delta, PointerDeviceKind kind) =>
    PointerScrollEvent(kind: kind, position: _point, scrollDelta: delta);
