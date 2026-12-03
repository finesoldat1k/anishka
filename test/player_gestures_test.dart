import 'package:anishka/ui/player/widgets/player_control_panel.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final mobile in [true, false]) {
    testWidgets('${mobile ? 'Android' : 'desktop'} surface tap policy', (
      tester,
    ) async {
      var visible = false;
      var toggles = 0;
      var seeks = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return SizedBox.expand(
                child: PlayerSurfaceGestures(
                  mobile: mobile,
                  controlsVisible: visible,
                  onSurfaceTap: () => false,
                  onReveal: () => setState(() => visible = true),
                  onTogglePlay: () => toggles++,
                  onDoubleTap: (_) => seeks++,
                  onSeekStart: (_) => seeks++,
                  onSeekUpdate: (_, _) {},
                  onSeekEnd: (_) {},
                  onSeekCancel: () {},
                ),
              );
            },
          ),
        ),
      );

      await tester.tapAt(const Offset(350, 280));
      await tester.pump(const Duration(milliseconds: 350));
      expect(visible, isTrue);
      expect(toggles, mobile ? 0 : 1);
      await tester.tapAt(const Offset(350, 280));
      await tester.pump(const Duration(milliseconds: 350));
      expect(toggles, mobile ? 1 : 2);
      expect(seeks, 0);
    });
  }

  testWidgets(
    'second Android touch pauses even inside the double-tap interval',
    (tester) async {
      var visible = false;
      var toggles = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return PlayerSurfaceGestures(
                mobile: true,
                controlsVisible: visible,
                onSurfaceTap: () => false,
                onReveal: () => setState(() => visible = true),
                onTogglePlay: () => toggles++,
                onDoubleTap: (_) => fail('unexpected seek'),
                onSeekStart: (_) {},
                onSeekUpdate: (_, _) {},
                onSeekEnd: (_) {},
                onSeekCancel: () {},
              );
            },
          ),
        ),
      );
      await tester.tapAt(const Offset(200, 200));
      await tester.pump(const Duration(milliseconds: 70));
      await tester.tapAt(const Offset(200, 200));
      await tester.pump();
      expect(toggles, 1);
    },
  );

  testWidgets('a hidden-controls swipe on Android only reveals controls', (
    tester,
  ) async {
    var seeks = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerSurfaceGestures(
          mobile: true,
          controlsVisible: false,
          onSurfaceTap: () => false,
          onReveal: () {},
          onTogglePlay: () {},
          onDoubleTap: (_) {},
          onSeekStart: (_) => seeks++,
          onSeekUpdate: (_, _) => seeks++,
          onSeekEnd: (_) => seeks++,
          onSeekCancel: () {},
        ),
      ),
    );
    await tester.dragFrom(const Offset(200, 200), const Offset(200, 0));
    await tester.pump();
    expect(seeks, 0);
  });

  testWidgets('desktop hover reveals controls and mouse click toggles pause', (
    tester,
  ) async {
    var reveals = 0;
    var toggles = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MouseRegion(
          onHover: (_) => reveals++,
          child: PlayerSurfaceGestures(
            mobile: false,
            controlsVisible: false,
            onSurfaceTap: () => false,
            onReveal: () => reveals++,
            onTogglePlay: () => toggles++,
            onDoubleTap: (_) {},
            onSeekStart: (_) {},
            onSeekUpdate: (_, _) {},
            onSeekEnd: (_) {},
            onSeekCancel: () {},
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(100, 100));
    await mouse.moveTo(const Offset(200, 200));
    await tester.pump();
    expect(reveals, greaterThan(0));
    await mouse.down(const Offset(200, 200));
    await mouse.up();
    await tester.pump(const Duration(milliseconds: 350));
    expect(toggles, 1);
    await mouse.removePointer();
  });

  testWidgets('double taps seek at the sides and toggle pause in the center', (
    tester,
  ) async {
    final seeks = <Offset>[];
    var toggles = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerSurfaceGestures(
          mobile: false,
          controlsVisible: true,
          onSurfaceTap: () => false,
          onReveal: () {},
          onTogglePlay: () => toggles++,
          onDoubleTap: seeks.add,
          onSeekStart: (_) {},
          onSeekUpdate: (_, _) {},
          onSeekEnd: (_) {},
          onSeekCancel: () {},
        ),
      ),
    );
    final surface = tester.getSize(find.byType(PlayerSurfaceGestures));
    Future<void> doubleTap(double fraction) async {
      final point = Offset(surface.width * fraction, surface.height / 2);
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 70));
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 350));
    }

    for (final fraction in [0.36, 0.5, 0.64]) {
      await doubleTap(fraction);
    }
    expect(seeks, isEmpty);
    expect(toggles, 3);
    await doubleTap(0.2);
    await doubleTap(0.8);
    expect(toggles, 3);
    expect(seeks.map((point) => point.dx), [
      surface.width * 0.2,
      surface.width * 0.8,
    ]);
  });

  testWidgets('surface tap dismisses an open menu without toggling playback', (
    tester,
  ) async {
    var menuOpen = true;
    var toggles = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerSurfaceGestures(
          mobile: false,
          controlsVisible: true,
          onSurfaceTap: () {
            final wasOpen = menuOpen;
            menuOpen = false;
            return wasOpen;
          },
          onReveal: () {},
          onTogglePlay: () => toggles++,
          onDoubleTap: (_) {},
          onSeekStart: (_) {},
          onSeekUpdate: (_, _) {},
          onSeekEnd: (_) {},
          onSeekCancel: () {},
        ),
      ),
    );
    await tester.tapAt(const Offset(350, 280));
    await tester.pump(const Duration(milliseconds: 350));
    expect(menuOpen, isFalse);
    expect(toggles, 0);
  });

  testWidgets(
    'panel gaps swallow taps, double taps, drags and scroll signals',
    (tester) async {
      var surfaceEvents = 0;
      var buttonTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  onPointerSignal: (_) => surfaceEvents++,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => surfaceEvents++,
                    onDoubleTap: () => surfaceEvents++,
                    onHorizontalDragUpdate: (_) => surfaceEvents++,
                    onVerticalDragUpdate: (_) => surfaceEvents++,
                  ),
                ),
              ),
              for (final top in [true, false])
                Align(
                  alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
                  child: PlayerControlPanel(
                    child: SizedBox(
                      width: double.infinity,
                      height: 120,
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () => buttonTaps++,
                            child: Text(top ? 'top' : 'bottom'),
                          ),
                          const Spacer(),
                          const SizedBox(width: 60),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      for (final y in [40.0, 550.0]) {
        await tester.tapAt(Offset(400, y));
        await tester.tapAt(Offset(400, y));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.dragFrom(Offset(400, y), const Offset(100, 0));
        await tester.dragFrom(Offset(400, y), const Offset(0, 20));
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: Offset(400, y),
            scrollDelta: const Offset(0, 40),
          ),
        );
      }
      expect(surfaceEvents, 0);
      await tester.tap(find.text('top'));
      await tester.tap(find.text('bottom'));
      expect(buttonTaps, 2);
      await tester.tapAt(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 350));
      expect(surfaceEvents, 1);
    },
  );
}
