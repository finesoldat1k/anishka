import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('wheel over a rail scrolls it and leaves the page in place', (
    tester,
  ) async {
    final page = ScrollController();
    final rail = ScrollController();
    addTearDown(page.dispose);
    addTearDown(rail.dispose);
    await tester.pumpWidget(_Page(page: page, rail: rail));

    Future<void> wheel(Offset delta, {Offset? at}) async {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: at ?? const Offset(200, 150),
          scrollDelta: delta,
        ),
      );
      await tester.pump();
    }

    await wheel(const Offset(0, 90));
    expect(rail.offset, 90);
    expect(page.offset, 0);
    await wheel(const Offset(0, -40));
    expect(rail.offset, 50);
    await wheel(const Offset(70, 0));
    expect(rail.offset, 120);
    rail.jumpTo(rail.position.maxScrollExtent);
    await tester.pump();
    await wheel(const Offset(0, 120));
    expect(rail.offset, rail.position.maxScrollExtent);
    expect(page.offset, 0);
    await wheel(const Offset(0, 100), at: const Offset(200, 350));
    expect(page.offset, 100);
  });

  testWidgets('rails without overflow leave the wheel to the page', (
    tester,
  ) async {
    final page = ScrollController();
    final rail = ScrollController();
    addTearDown(page.dispose);
    addTearDown(rail.dispose);
    await tester.pumpWidget(_Page(page: page, rail: rail, items: 1));
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: Offset(200, 150),
        scrollDelta: Offset(0, 90),
      ),
    );
    await tester.pump();
    expect(page.offset, 90);
    expect(rail.offset, 0);
  });

  testWidgets(
    'touch drag remains horizontal and reverse direction is respected',
    (tester) async {
      final page = ScrollController();
      final rail = ScrollController();
      addTearDown(page.dispose);
      addTearDown(rail.dispose);
      await tester.pumpWidget(_Page(page: page, rail: rail, reverse: true));
      rail.jumpTo(200);
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: Offset(200, 150),
          scrollDelta: Offset(0, 80),
        ),
      );
      await tester.pump();
      expect(rail.offset, 120);
      await tester.dragFrom(const Offset(200, 150), const Offset(90, 0));
      await tester.pumpAndSettle();
      expect(rail.offset, greaterThan(120));
      expect(page.offset, 0);
    },
  );

  testWidgets('PageView changes pages with the wheel', (tester) async {
    final controller = PageController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: PageView(
          controller: controller,
          scrollBehavior: const AppScrollBehavior(),
          children: const [
            ColoredBox(color: Colors.red),
            ColoredBox(color: Colors.blue),
          ],
        ),
      ),
    );
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: Offset(200, 150),
        scrollDelta: Offset(0, 500),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.page, 1);
  });
}

class _Page extends StatelessWidget {
  const _Page({
    required this.page,
    required this.rail,
    this.items = 20,
    this.reverse = false,
  });
  final ScrollController page;
  final ScrollController rail;
  final int items;
  final bool reverse;

  @override
  Widget build(BuildContext context) => MaterialApp(
    scrollBehavior: const AppScrollBehavior(),
    home: Scaffold(
      body: SingleChildScrollView(
        controller: page,
        child: Column(
          children: [
            const SizedBox(height: 100),
            SizedBox(
              height: 100,
              child: ListView.builder(
                controller: rail,
                reverse: reverse,
                scrollDirection: Axis.horizontal,
                itemCount: items,
                itemExtent: 140,
                itemBuilder: (context, index) => Center(child: Text('$index')),
              ),
            ),
            const SizedBox(height: 1600),
          ],
        ),
      ),
    ),
  );
}
