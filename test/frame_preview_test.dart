import 'dart:async';
import 'dart:typed_data';

import 'package:anishka/data/services/playback/frame_extractor.dart';
import 'package:anishka/ui/player/view_models/frame_preview_controller.dart';
import 'package:anishka/ui/player/widgets/player_seek_bar.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('hover requests are debounced and do not seek playback', (
    tester,
  ) async {
    final extractor = _Extractor();
    final preview = FramePreviewController(extractor);
    var seeks = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: PlayerSeekBar(
                value: 0,
                total: 100000,
                buffer: 0,
                preview: preview,
                onStart: (_) => seeks++,
                onChanged: (_) => seeks++,
                onEnd: (_) => seeks++,
              ),
            ),
          ),
        ),
      ),
    );
    final slider = find.byKey(const ValueKey('player-seek-slider'));
    final rect = tester.getRect(slider);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: rect.center);
    await mouse.moveTo(rect.center);
    await tester.pump();
    expect(find.text('0:50'), findsOneWidget);
    expect(find.byKey(const ValueKey('seek-preview')), findsOneWidget);
    expect(extractor.calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 200));
    expect(extractor.calls, [const Duration(seconds: 50)]);
    expect(seeks, 0);
    expect(find.byType(Image), findsNothing);
    expect(find.text('кадр недоступен'), findsOneWidget);
    await mouse.moveTo(Offset(rect.left + 1, rect.center.dy));
    await tester.pump();
    expect(find.text('0:00'), findsOneWidget);
    await mouse.moveTo(Offset(rect.right - 1, rect.center.dy));
    await tester.pump();
    expect(find.text('1:40'), findsOneWidget);
    await mouse.moveTo(const Offset(1, 1));
    await tester.pump();
    expect(find.byKey(const ValueKey('seek-preview')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    preview.dispose();
    await mouse.removePointer();
  });

  testWidgets('stale decoder results never appear at a new timestamp', (
    tester,
  ) async {
    final first = Completer<Uint8List?>();
    final extractor = _Extractor()..result = (_) => first.future;
    final preview = FramePreviewController(extractor, delay: Duration.zero);
    preview.show(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 1));
    preview.show(const Duration(seconds: 20));
    await tester.pump(const Duration(milliseconds: 1));
    expect(extractor.calls, hasLength(1));
    first.complete(Uint8List.fromList([10]));
    extractor.result = (_) async => Uint8List.fromList([20]);
    await tester.pump();
    expect(preview.bytes, orderedEquals([20]));
    expect(extractor.calls, [
      const Duration(seconds: 10),
      const Duration(seconds: 20),
    ]);
    preview.show(const Duration(seconds: 10));
    expect(preview.bytes, orderedEquals([10]));
    expect(extractor.calls, hasLength(2));
    preview.dispose();
  });

  testWidgets('returning to a pending timestamp reuses the decoded frame', (
    tester,
  ) async {
    final frame = Completer<Uint8List?>();
    final extractor = _Extractor()..result = (_) => frame.future;
    final preview = FramePreviewController(extractor, delay: Duration.zero);
    addTearDown(preview.dispose);

    preview.show(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 1));
    preview.show(const Duration(seconds: 20));
    await tester.pump(const Duration(milliseconds: 1));
    preview.show(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 1));
    expect(extractor.calls, [const Duration(seconds: 10)]);

    frame.complete(Uint8List.fromList([10]));
    await tester.pump();

    expect(preview.loading, isFalse);
    expect(preview.bytes, orderedEquals([10]));
    expect(extractor.calls, [const Duration(seconds: 10)]);
  });

  testWidgets('empty decoder output is unavailable and can be retried', (
    tester,
  ) async {
    final extractor = _Extractor()..result = (_) async => Uint8List(0);
    final preview = FramePreviewController(extractor, delay: Duration.zero);
    addTearDown(preview.dispose);

    preview.show(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 1));

    expect(preview.loading, isFalse);
    expect(preview.bytes, isNull);

    extractor.result = (_) async => Uint8List.fromList([10]);
    preview.hide();
    preview.show(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 1));

    expect(preview.bytes, orderedEquals([10]));
    expect(extractor.calls, [
      const Duration(seconds: 10),
      const Duration(seconds: 10),
    ]);
  });

  testWidgets('cached frame bytes are isolated from decoder and UI changes', (
    tester,
  ) async {
    final decoded = Uint8List.fromList([10]);
    final extractor = _Extractor()..result = (_) async => decoded;
    final preview = FramePreviewController(extractor, delay: Duration.zero);
    addTearDown(preview.dispose);

    preview.show(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 1));
    decoded[0] = 20;

    preview.hide();
    preview.show(const Duration(seconds: 10));
    expect(preview.bytes, orderedEquals([10]));

    preview.bytes![0] = 30;
    preview.hide();
    preview.show(const Duration(seconds: 10));
    expect(preview.bytes, orderedEquals([10]));
  });

  testWidgets('a failed pending frame does not cancel a newer retry', (
    tester,
  ) async {
    final first = Completer<Uint8List?>();
    final extractor = _Extractor()..result = (_) => first.future;
    final preview = FramePreviewController(extractor, delay: Duration.zero);
    addTearDown(preview.dispose);

    preview.show(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 1));
    preview.hide();
    preview.show(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 1));

    extractor.result = (_) async => Uint8List.fromList([10]);
    first.complete(null);
    await tester.pump();

    expect(preview.loading, isFalse);
    expect(preview.bytes, orderedEquals([10]));
    expect(extractor.calls, [
      const Duration(seconds: 10),
      const Duration(seconds: 10),
    ]);
  });

  testWidgets('late hover callbacks after disposal do not restart work', (
    tester,
  ) async {
    final extractor = _Extractor();
    final preview = FramePreviewController(extractor, delay: Duration.zero);

    preview.dispose();
    preview.show(const Duration(seconds: 10));
    preview.hide();
    await tester.pump(const Duration(milliseconds: 1));

    expect(extractor.calls, isEmpty);
    expect(extractor.disposed, isTrue);
  });

  testWidgets('LRU cache is bounded and failed frames are retryable', (
    tester,
  ) async {
    final extractor = _Extractor()
      ..result = (time) async => Uint8List.fromList([time.inSeconds]);
    final preview = FramePreviewController(
      extractor,
      delay: Duration.zero,
      capacity: 2,
    );
    for (var second = 1; second <= 3; second++) {
      preview.show(Duration(seconds: second));
      await tester.pump(const Duration(milliseconds: 1));
    }
    preview.show(const Duration(seconds: 1));
    expect(preview.bytes, isNull);
    await tester.pump(const Duration(milliseconds: 1));
    expect(extractor.calls, hasLength(4));
    extractor.result = (_) async => null;
    preview.show(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 1));
    expect(preview.loading, isFalse);
    expect(preview.bytes, isNull);
    preview.hide();
    preview.show(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 1));
    expect(extractor.calls, hasLength(6));
    preview.dispose();
  });

  testWidgets('leaving or disposing cancels pending hover work', (
    tester,
  ) async {
    final extractor = _Extractor();
    final preview = FramePreviewController(extractor);
    preview.show(const Duration(seconds: 1));
    preview.hide();
    await tester.pump(const Duration(seconds: 1));
    expect(extractor.calls, isEmpty);
    preview.show(const Duration(seconds: 2));
    preview.dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(extractor.calls, isEmpty);
    expect(extractor.disposed, isTrue);
  });
}

class _Extractor implements FrameExtractor {
  final calls = <Duration>[];
  bool disposed = false;
  Future<Uint8List?> Function(Duration) result = (_) async => null;
  @override
  bool get supported => true;
  @override
  Future<Uint8List?> extract(Duration position) {
    calls.add(position);
    return result(position);
  }

  @override
  Future<void> dispose() async => disposed = true;
}
