import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _background = Color(0xFF2468AC);

void main() {
  testWidgets('one highlight crosses nested placeholders in page order', (
    tester,
  ) async {
    final capture = GlobalKey();
    var builds = 0;
    await tester.pumpWidget(
      _surface(
        capture,
        SkeletonRegion(
          child: Builder(
            builder: (context) {
              builds++;
              return const Stack(
                children: [
                  Positioned(
                    left: 20,
                    top: 40,
                    child: SkeletonBox(width: 120, height: 120),
                  ),
                  Positioned(
                    left: 220,
                    top: 40,
                    child: SkeletonRegion(
                      child: SkeletonBox(width: 160, height: 120),
                    ),
                  ),
                  Offstage(child: SkeletonBox(width: 400, height: 200)),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 1);

    await tester.pump(const Duration(milliseconds: 800));
    final first = await _pixels(tester, capture);
    expect(_red(first, 80, 100), greaterThan(_red(first, 300, 100) + 15));

    await tester.pump(const Duration(milliseconds: 500));
    final second = await _pixels(tester, capture);
    expect(_red(second, 300, 100), greaterThan(_red(second, 80, 100) + 15));
    for (final pixels in [first, second]) {
      expect(_color(pixels, 190, 100), _background);
      expect(_color(pixels, 20, 40), _background);
      expect(_color(pixels, 390, 190), _background);
    }
    expect(builds, 1, reason: 'animation repaints without rebuilding content');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'highlight respects the viewport and rounded clips after scroll',
    (tester) async {
      final capture = GlobalKey();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        _surface(
          capture,
          SkeletonRegion(
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(40),
                child: SizedBox(
                  width: 240,
                  height: 100,
                  child: ListView.builder(
                    controller: scroll,
                    itemCount: 8,
                    itemExtent: 80,
                    itemBuilder: (context, index) => const SkeletonBox(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      scroll.jumpTo(35);
      await tester.pump(const Duration(milliseconds: 1050));
      final pixels = await _pixels(tester, capture);
      expect(_red(pixels, 200, 100), greaterThan(40));
      for (final point in [
        (80, 50),
        (80, 149),
        (319, 50),
        (200, 30),
        (200, 170),
      ]) {
        expect(_color(pixels, point.$1, point.$2), _background);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('loading starts and stops its only ticker as content changes', (
    tester,
  ) async {
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    await tester.pumpWidget(
      _surface(
        GlobalKey(),
        SkeletonRegion(
          child: ValueListenableBuilder(
            valueListenable: loading,
            builder: (context, value, child) => value
                ? const Column(
                    children: [
                      SkeletonBox(height: 40),
                      SkeletonRegion(child: SkeletonBox(height: 40)),
                    ],
                  )
                : const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 1);
    loading.value = false;
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    loading.value = true;
    await tester.pump();
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 1);
    expect(tester.takeException(), isNull);
  });

  for (final shared in [false, true]) {
    testWidgets('sliver highlight renders with a shared page: $shared', (
      tester,
    ) async {
      final capture = GlobalKey();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      final content = CustomScrollView(
        controller: scroll,
        slivers: [
          SliverToBoxAdapter(
            child: shared
                ? const SkeletonBox(height: 40)
                : const SizedBox(height: 40),
          ),
          SliverSkeletonList(
            itemExtent: 80,
            count: 4,
            itemBuilder: (context, index) => SkeletonRail(
              itemWidth: 140,
              height: 80,
              itemBuilder: (context, index) => const SkeletonBox(),
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        _surface(capture, shared ? SkeletonRegion(child: content) : content),
      );
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 1);
      scroll.jumpTo(20);
      await tester.pump(const Duration(milliseconds: 1050));
      final pixels = await _pixels(tester, capture);
      expect(_red(pixels, 200, 60), greaterThan(40));
      expect(_color(pixels, 145, 60), _background);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('reduced motion can be changed while loading', (tester) async {
    final reduced = ValueNotifier(false);
    addTearDown(reduced.dispose);
    final capture = GlobalKey();
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: reduced,
        builder: (context, value, child) => _surface(
          capture,
          const SkeletonRegion(child: SkeletonBox()),
          reducedMotion: value,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1050));
    final animated = await _pixels(tester, capture);
    reduced.value = true;
    await tester.pumpAndSettle();
    final still = await _pixels(tester, capture);
    expect(_red(animated, 200, 100), greaterThan(_red(still, 200, 100) + 20));
    expect(tester.binding.transientCallbackCount, 0);
    reduced.value = false;
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 1);
  });

  testWidgets('a standalone placeholder supports a global key', (tester) async {
    final box = GlobalKey();
    await tester.pumpWidget(
      _surface(GlobalKey(), SkeletonBox(key: box, width: 100, height: 60)),
    );
    await tester.pump();
    expect(box.currentContext, isNotNull);
    expect(tester.binding.transientCallbackCount, 1);
    expect(tester.takeException(), isNull);
  });
}

Widget _surface(
  GlobalKey capture,
  Widget child, {
  bool reducedMotion = false,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reducedMotion),
    child: Center(
      child: RepaintBoundary(
        key: capture,
        child: SizedBox(
          width: 400,
          height: 200,
          child: ColoredBox(color: _background, child: child),
        ),
      ),
    ),
  ),
);

Future<ByteData> _pixels(WidgetTester tester, GlobalKey capture) async {
  return (await tester.runAsync(() async {
    final boundary =
        capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!;
  }))!;
}

int _red(ByteData pixels, int x, int y) => pixels.getUint8((y * 400 + x) * 4);

Color _color(ByteData pixels, int x, int y) {
  final index = (y * 400 + x) * 4;
  return Color.fromARGB(
    pixels.getUint8(index + 3),
    pixels.getUint8(index),
    pixels.getUint8(index + 1),
    pixels.getUint8(index + 2),
  );
}
