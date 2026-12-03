import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/player/widgets/player_bottom_controls.dart';
import 'package:anishka/ui/player/widgets/player_completion.dart';
import 'package:anishka/ui/player/widgets/player_speed_panel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('episode action displays its remaining-time progress', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: PlayerCompletionAction(
              hasNext: true,
              progress: 0.4,
              label: 'следующая серия',
              onPressed: () {},
            ),
          ),
        ),
      ),
    );

    expect(
      tester
          .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .widthFactor,
      0.4,
    );
    expect(find.text('следующая серия'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'speed snaps to every step, keeps 1x centered and supports keys',
    (tester) async {
      final changes = <double>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 500,
                child: PlayerSpeedPanel(rate: 1, onChanged: changes.add),
              ),
            ),
          ),
        ),
      );
      final slider = find.byKey(const ValueKey('player-speed-slider'));
      expect(tester.widget<Slider>(slider).value, 0.5);
      final rect = tester.getRect(slider);
      const positions = [0.0, 1 / 6, 1 / 3, 0.5, 0.625, 0.75, 0.875, 1.0];
      const rates = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
      for (var index = 0; index < rates.length; index++) {
        await tester.tapAt(
          Offset(
            rect.left + 16 + positions[index] * (rect.width - 32),
            rect.center.dy,
          ),
        );
        await tester.pump();
        expect(changes.last, rates[index]);
        expect(
          tester.widget<Slider>(slider).value,
          closeTo(positions[index], 0.001),
        );
      }
      // A touch between marks stays on the nearest supported speed.
      await tester.tapAt(
        Offset(rect.left + 16 + 0.71 * (rect.width - 32), rect.center.dy),
      );
      await tester.pump();
      expect(changes.last, 1.5);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(changes.last, 1.25);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changes.last, 1.5);
      await tester.tapAt(Offset(rect.center.dx, rect.center.dy));
      await tester.pump();
      expect(changes.last, 1);
      expect(tester.widget<Slider>(slider).value, 0.5);
    },
  );

  for (final hasNext in [true, false]) {
    for (final viewport in [
      (size: const Size(320, 640), scale: 1.0),
      (size: const Size(390, 844), scale: 1.8),
      (size: const Size(740, 360), scale: 1.6),
      (size: const Size(1440, 900), scale: 1.0),
    ]) {
      testWidgets(
        'completion action is above the timeline, next=$hasNext, $viewport',
        (tester) async {
          tester.view.physicalSize = viewport.size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          var pressed = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: buildAppTheme(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(viewport.scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: PlayerBottomControls(
                      seekBar: const SizedBox(
                        key: ValueKey('test-timeline'),
                        height: 40,
                        width: double.infinity,
                      ),
                      playing: false,
                      completed: true,
                      completionAction: PlayerCompletionAction(
                        hasNext: hasNext,
                        onPressed: () => pressed++,
                      ),
                      volume: 80,
                      rate: 1,
                      skipDuration: const Duration(seconds: 90),
                      onPlay: () {},
                      onPrevious: null,
                      onNext: null,
                      onSeekBack: () {},
                      onSeekForward: () {},
                      onSkip: () {},
                      onVolume: (_) {},
                      onMute: () {},
                      onSpeed: () {},
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          final action = find.byKey(const ValueKey('player-completion-action'));
          final actionRect = tester.getRect(action);
          final timeline = tester.getRect(
            find.byKey(const ValueKey('test-timeline')),
          );
          expect(actionRect.bottom, lessThan(timeline.top));
          expect(actionRect.right, closeTo(timeline.right, 0.1));
          expect(actionRect.left, greaterThanOrEqualTo(0));
          expect(
            find.text(hasNext ? 'смотреть далее' : 'вы досмотрели аниме'),
            findsOneWidget,
          );
          expect(find.byTooltip('пересмотреть'), findsOneWidget);
          await tester.tap(action);
          expect(pressed, 1);
        },
      );
    }
  }
}
