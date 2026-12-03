import 'package:anishka/ui/player/view_models/player_seek_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late PlayerSeekController controller;
  late List<Duration> seeks;

  setUp(() {
    seeks = [];
    controller = PlayerSeekController(
      onSeek: (target) async => seeks.add(target),
      onInteraction: () {},
      onGestureStart: () {},
      canSeek: () => true,
      totalDuration: () => const Duration(minutes: 20),
    );
  });

  testWidgets('repeated shortcuts produce one accumulated backend seek', (
    tester,
  ) async {
    controller.position.value = const Duration(seconds: 30);
    await controller.seekRelative(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 200));
    await controller.seekRelative(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 449));
    expect(seeks, isEmpty);
    expect(controller.feedback.value!.delta, const Duration(seconds: 20));
    await tester.pump(const Duration(milliseconds: 1));
    expect(seeks, [const Duration(seconds: 50)]);
    controller.dispose();
  });

  testWidgets('cancelling a gesture resumes a queued shortcut seek', (
    tester,
  ) async {
    controller.position.value = const Duration(seconds: 30);
    await controller.seekRelative(const Duration(seconds: 10));
    controller.startGesture();
    controller.updateGesture(50, 300);
    controller.cancelGesture();
    await tester.pump(const Duration(milliseconds: 450));
    expect(seeks, [const Duration(seconds: 40)]);
    controller.dispose();
  });

  testWidgets('disposal cancels pending gestures, seeks and feedback timers', (
    tester,
  ) async {
    await controller.seekRelative(const Duration(seconds: 10));
    controller.dispose();
    await tester.pump(const Duration(seconds: 2));
    expect(seeks, isEmpty);
  });

  testWidgets('opposite shortcuts do not retain a stale pending position', (
    tester,
  ) async {
    controller.position.value = const Duration(seconds: 30);
    await controller.seekRelative(const Duration(seconds: 10));
    await controller.seekRelative(const Duration(seconds: -10));
    await tester.pump(const Duration(milliseconds: 450));
    expect(seeks, isEmpty);
    controller.position.value = const Duration(seconds: 40);
    await controller.seekRelative(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 450));
    expect(seeks, [const Duration(seconds: 50)]);
    controller.dispose();
  });

  testWidgets('a gesture without movement clears its feedback', (tester) async {
    controller.startGesture();
    controller.endGesture();
    expect(controller.feedback.value, isNull);
    controller.dispose();
  });

  test('timeline seek clamps to episode bounds', () async {
    await controller.seekTo(const Duration(seconds: -1));
    await controller.seekTo(const Duration(hours: 1));
    expect(seeks, [Duration.zero, const Duration(minutes: 20)]);
    controller.dispose();
  });
}
