import 'dart:async';

import 'package:anishka/ui/player/view_models/playback_recovery.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('retries indefinitely with capped backoff and coalesced errors', (
    tester,
  ) async {
    var attempts = 0;
    late PlaybackRecovery recovery;
    recovery = PlaybackRecovery(
      onRetry: () async {
        attempts++;
        recovery.schedule();
        recovery.schedule();
      },
      onChanged: () {},
    );
    addTearDown(recovery.dispose);

    recovery.schedule();
    recovery.schedule();
    for (final delay in [1, 2, 4, 8, 15, 15, 15, 15, 15, 15, 15, 15]) {
      final previous = attempts;
      await tester.pump(Duration(milliseconds: delay * 1000 - 1));
      expect(attempts, previous);
      await tester.pump(const Duration(milliseconds: 1));
      expect(attempts, previous + 1);
      expect(recovery.recovering, isTrue);
    }
  });

  testWidgets('never overlaps slow retry requests', (tester) async {
    var attempts = 0;
    final pending = Completer<void>();
    final recovery = PlaybackRecovery(
      onRetry: () async {
        attempts++;
        await pending.future;
      },
      onChanged: () {},
    );
    addTearDown(recovery.dispose);

    recovery.schedule();
    await tester.pump(const Duration(seconds: 1));
    recovery.schedule();
    recovery.schedule();
    await tester.pump(const Duration(minutes: 2));
    expect(attempts, 1);

    pending.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(attempts, 2);
  });

  testWidgets('retry exceptions schedule another attempt', (tester) async {
    var attempts = 0;
    final recovery = PlaybackRecovery(
      onRetry: () async {
        attempts++;
        throw StateError('offline');
      },
      onChanged: () {},
    );
    addTearDown(recovery.dispose);

    recovery.schedule();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    expect(attempts, 2);
  });

  testWidgets('a successful open still recovers when no progress follows', (
    tester,
  ) async {
    var attempts = 0;
    late PlaybackRecovery recovery;
    recovery = PlaybackRecovery(
      onRetry: () async {
        attempts++;
        recovery.watchForProgress(expected: true);
      },
      onChanged: () {},
    );
    addTearDown(recovery.dispose);

    recovery.watchForProgress(expected: true);
    await tester.pump(const Duration(seconds: 30));
    expect(recovery.recovering, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(attempts, 1);
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 2));
    expect(attempts, 2);
  });

  testWidgets('real progress cancels retry and resets backoff', (tester) async {
    var attempts = 0;
    final recovery = PlaybackRecovery(
      onRetry: () async => attempts++,
      onChanged: () {},
    );
    addTearDown(recovery.dispose);

    recovery.schedule();
    await tester.pump(const Duration(seconds: 1));
    recovery.schedule();
    recovery.progressed();
    expect(recovery.recovering, isFalse);
    await tester.pump(const Duration(minutes: 1));
    expect(attempts, 1);

    recovery.schedule();
    await tester.pump(const Duration(seconds: 1));
    expect(attempts, 2);
  });

  testWidgets('paused or completed playback has no stall retries', (
    tester,
  ) async {
    var attempts = 0;
    final recovery = PlaybackRecovery(
      onRetry: () async => attempts++,
      onChanged: () {},
    );
    addTearDown(recovery.dispose);

    recovery.watchForProgress(expected: true);
    await tester.pump(const Duration(seconds: 10));
    recovery.watchForProgress(expected: false);
    await tester.pump(const Duration(minutes: 2));
    expect(attempts, 0);

    recovery.watchForProgress(expected: true);
    recovery.reset();
    await tester.pump(const Duration(minutes: 2));
    expect(attempts, 0);
  });

  testWidgets('changing episodes cancels pending retry and stale failures', (
    tester,
  ) async {
    var attempts = 0;
    final pending = Completer<void>();
    final recovery = PlaybackRecovery(
      onRetry: () async {
        attempts++;
        await pending.future;
      },
      onChanged: () {},
    );
    addTearDown(recovery.dispose);

    recovery.schedule();
    await tester.pump(const Duration(seconds: 1));
    recovery.reset();
    pending.completeError(StateError('old episode failed'));
    await tester.pump();
    await tester.pump(const Duration(minutes: 2));
    expect(attempts, 1);
    expect(recovery.recovering, isFalse);
  });

  testWidgets('disposing cancels retry and watchdog timers', (tester) async {
    var attempts = 0;
    final recovery = PlaybackRecovery(
      onRetry: () async => attempts++,
      onChanged: () {},
    );
    recovery.watchForProgress(expected: true);
    recovery.schedule();
    recovery.dispose();
    await tester.pump(const Duration(minutes: 2));
    expect(attempts, 0);
  });

  testWidgets('background suspension holds retries until foreground resume', (
    tester,
  ) async {
    var attempts = 0;
    final recovery = PlaybackRecovery(
      onRetry: () async => attempts++,
      onChanged: () {},
    );
    addTearDown(recovery.dispose);

    recovery.schedule();
    recovery.suspend();
    recovery.watchForProgress(expected: true);
    await tester.pump(const Duration(minutes: 2));
    expect(attempts, 0);

    recovery.resume();
    await tester.pump(const Duration(seconds: 1));
    expect(attempts, 1);
  });

  group('playback checkpoint', () {
    test('keeps the timestamp through repeated failed opens', () {
      final checkpoint = PlaybackCheckpoint()
        ..restore(const Duration(minutes: 12, seconds: 34));
      for (var attempt = 0; attempt < 5; attempt++) {
        expect(checkpoint.update(Duration.zero), isFalse);
        expect(checkpoint.update(const Duration(seconds: 1)), isFalse);
        expect(checkpoint.position, const Duration(minutes: 12, seconds: 34));
        checkpoint.restore(checkpoint.position);
      }
      expect(
        checkpoint.update(const Duration(minutes: 12, seconds: 35)),
        isTrue,
      );
      expect(checkpoint.position, const Duration(minutes: 12, seconds: 35));
    });

    test('ignores an unexpected zero after playback has resumed', () {
      final checkpoint = PlaybackCheckpoint();
      checkpoint.update(const Duration(minutes: 5));
      expect(checkpoint.update(Duration.zero), isFalse);
      expect(checkpoint.position, const Duration(minutes: 5));
    });

    test('allows keyframe rounding and deliberate backward seeks', () {
      final checkpoint = PlaybackCheckpoint()
        ..restore(const Duration(minutes: 5));
      expect(
        checkpoint.update(const Duration(minutes: 4, seconds: 59)),
        isTrue,
      );
      checkpoint.restore(const Duration(seconds: 20));
      expect(checkpoint.update(const Duration(seconds: 20)), isTrue);
      expect(checkpoint.position, const Duration(seconds: 20));
      checkpoint.restore(Duration.zero);
      expect(checkpoint.update(Duration.zero), isTrue);
      expect(checkpoint.position, Duration.zero);
    });
  });
}
