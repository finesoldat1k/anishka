import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anishka/ui/core/widgets/holiday_overlay.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'snow and garland animate without rebuilding or blocking the page',
    (tester) async {
      final enabled = ValueNotifier(true);
      final scroll = ScrollController();
      addTearDown(enabled.dispose);
      addTearDown(scroll.dispose);
      var taps = 0;
      var builds = 0;
      final capture = GlobalKey();
      final page = Builder(
        builder: (context) {
          builds++;
          return Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () => taps++,
                  child: const Text('кнопка под гирляндой'),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: scroll,
                    itemCount: 60,
                    itemBuilder: (context, index) =>
                        SizedBox(height: 48, child: Text('аниме $index')),
                  ),
                ),
              ],
            ),
          );
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder(
            valueListenable: enabled,
            child: page,
            builder: (context, enabled, child) => RepaintBoundary(
              key: capture,
              child: HolidayOverlay(enabled: enabled, child: child!),
            ),
          ),
        ),
      );
      await tester.pump();
      final contentRect = tester.getRect(find.byType(ListView));
      final originalBuilds = builds;
      final first = await _pixels(tester, capture);
      await tester.pump(const Duration(milliseconds: 800));
      expect(await _pixels(tester, capture), isNot(orderedEquals(first)));
      expect(builds, originalBuilds);
      await tester.tap(find.text('кнопка под гирляндой'));
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pump(const Duration(seconds: 1));
      expect(taps, 1);
      expect(scroll.offset, greaterThan(0));

      enabled.value = false;
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('holiday-snow')), findsNothing);
      expect(find.byKey(const ValueKey('holiday-garland')), findsNothing);
      expect(tester.getRect(find.byType(ListView)), contentRect);
      expect(builds, originalBuilds);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'reduced motion keeps decorations still and schedules no animation',
    (tester) async {
      final capture = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: RepaintBoundary(
            key: capture,
            child: const HolidayOverlay(
              enabled: true,
              child: ColoredBox(color: Color(0xFF10151D)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('holiday-garland')), findsOneWidget);
      final first = await _pixels(tester, capture);
      await tester.pump(const Duration(seconds: 2));
      expect(await _pixels(tester, capture), orderedEquals(first));
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('holiday animation stops while the application is hidden', (
    tester,
  ) async {
    final capture = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: capture,
          child: const HolidayOverlay(
            enabled: true,
            child: ColoredBox(color: Color(0xFF10151D)),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    await tester.pump();
    final paused = await _pixels(tester, capture);
    await tester.pump(const Duration(seconds: 2));
    expect(await _pixels(tester, capture), orderedEquals(paused));
    expect(tester.binding.transientCallbackCount, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(await _pixels(tester, capture), isNot(orderedEquals(paused)));
    expect(tester.takeException(), isNull);
  });
}

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 0.5);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        return data!.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    }))!;
