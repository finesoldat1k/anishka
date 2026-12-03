import 'package:anishka/ui/core/navigation/page_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PageHistoryEntry entry(String location, [Object? extra]) =>
      PageHistoryEntry(location, extra);

  test('keeps at most four pages including the current one', () {
    final history = PageHistory();

    history.record(entry('/a'), stackDepth: 1);
    history.record(entry('/b'), stackDepth: 2);
    history.record(entry('/c'), stackDepth: 3);
    history.record(entry('/d'), stackDepth: 4);
    history.record(entry('/e'), stackDepth: 5);

    expect(history.length, 4);
    expect(history.current?.location, '/e');
    expect(history.canGoBack, isTrue);
  });

  test('a recorded pop moves back inside the buffer', () {
    final history = PageHistory();
    history.record(entry('/a'), stackDepth: 1);
    history.record(entry('/b'), stackDepth: 2);
    history.record(entry('/c'), stackDepth: 3);

    history.record(entry('/b'), stackDepth: 2);

    expect(history.current?.location, '/b');
    expect(history.canGoForward, isTrue);
    expect(history.forward?.location, '/c');
    expect(history.back?.location, '/a');
  });

  test('a pop past the buffer restarts history from the opened page', () {
    final history = PageHistory();
    history.record(entry('/a'), stackDepth: 1);
    history.record(entry('/b'), stackDepth: 2);
    history.record(entry('/c'), stackDepth: 3);
    history.record(entry('/d'), stackDepth: 4);
    history.record(entry('/e'), stackDepth: 5);

    // Five pops walk the real stack down to '/a', which left the buffer.
    history.record(entry('/d'), stackDepth: 4);
    history.record(entry('/c'), stackDepth: 3);
    history.record(entry('/b'), stackDepth: 2);
    history.record(entry('/a'), stackDepth: 1);

    expect(history.length, 1);
    expect(history.current?.location, '/a');
    expect(history.canGoBack, isFalse);
    expect(history.canGoForward, isFalse);
  });

  test('a new page after going back discards the forward branch', () {
    final history = PageHistory();
    history.record(entry('/a'), stackDepth: 1);
    history.record(entry('/b'), stackDepth: 2);
    history.record(entry('/c'), stackDepth: 3);

    history.record(entry('/b'), stackDepth: 2);
    expect(history.canGoForward, isTrue);

    history.record(entry('/d'), stackDepth: 3);

    expect(history.current?.location, '/d');
    expect(history.canGoForward, isFalse);
    expect(history.length, 3);
  });

  test('a forward push reuses the next entry and keeps the branch', () {
    final history = PageHistory();
    history.record(entry('/a'), stackDepth: 1);
    history.record(entry('/b'), stackDepth: 2);
    history.record(entry('/c'), stackDepth: 3);

    history.record(entry('/b'), stackDepth: 2);
    history.record(entry('/c'), stackDepth: 3);

    expect(history.current?.location, '/c');
    expect(history.length, 3);
    expect(history.back?.location, '/b');
  });

  test('entries differ when the extra object differs', () {
    final history = PageHistory();
    final extra = Object();
    history.record(entry('/a'), stackDepth: 1);
    history.record(entry('/b', extra), stackDepth: 2);
    history.record(entry('/a'), stackDepth: 1);

    history.record(entry('/b', Object()), stackDepth: 2);

    // A fresh extra object is a different page: the forward branch is gone.
    expect(history.current?.extra, isNot(same(extra)));
    expect(history.canGoForward, isFalse);
  });

  test('a go to an existing entry moves to it without growing history', () {
    final history = PageHistory();
    history.record(entry('/a'), stackDepth: 1);
    history.record(entry('/b'), stackDepth: 2);
    history.record(entry('/c'), stackDepth: 3);

    history.record(entry('/a'), stackDepth: 1);

    expect(history.current?.location, '/a');
    expect(history.canGoBack, isFalse);
    expect(history.canGoForward, isTrue);
    expect(history.forward?.location, '/b');
  });
}
