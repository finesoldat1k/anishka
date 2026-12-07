import 'dart:async';

import 'package:anishka/config/discord_messages.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/discord/discord_presence_service.dart';
import 'package:anishka/data/services/discord/discord_rpc_client.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Client implements DiscordRpcClient {
  // An async cancellation keeps completion inside FakeAsync's zone. Dart's
  // cached completed futures can otherwise escape its microtask queue.
  final controller = StreamController<DiscordRpcEvent>(onCancel: () async {});
  final sent = <(DiscordActivity, DateTime)>[];
  final operations = <String>[];
  Completer<void>? connecting;
  Completer<void>? publishing;
  bool failConnect = false;
  bool failPublish = false;

  @override
  Stream<DiscordRpcEvent> get events => controller.stream;
  @override
  Future<void> connect() async {
    operations.add('connect');
    if (failConnect) throw StateError('Discord is closed');
    await connecting?.future;
  }

  @override
  Future<void> publish(DiscordActivity activity, DateTime startedAt) async {
    operations.add('publish');
    if (failPublish) throw StateError('Connection lost');
    sent.add((activity, startedAt));
    await publishing?.future;
  }

  @override
  Future<void> clear() async => operations.add('clear');
  @override
  Future<void> close() async {
    operations.add('close');
    // The subscription has already been cancelled by the service. Closing this
    // in-memory controller has no remaining work to wait for.
    unawaited(controller.close());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences preferences;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  const details = DiscordActivity(
    details: 'Рассматривает аниме',
    state: 'Фрирен',
  );
  const search = DiscordActivity(details: 'Ищет аниме', state: 'Поиск');
  final start = DateTime.utc(2026, 12, 7, 12);

  test('unsupported platforms never create an RPC client', () {
    fakeAsync((time) {
      var connections = 0;
      final service = DiscordPresenceService(
        preferences,
        supported: false,
        clientFactory: () {
          connections++;
          return _Client();
        },
      )..start();
      service.setActivity(details);
      time.elapse(const Duration(minutes: 1));
      expect(connections, 0);
      expect(service.status, DiscordPresenceStatus.unsupported);
      service.dispose();
      time.flushMicrotasks();
      expect(time.pendingTimers, isEmpty);
    });
  });

  test(
    'connection publishes the latest page and keeps one application timer',
    () {
      fakeAsync((time) {
        final client = _Client()..connecting = Completer<void>();
        final service = DiscordPresenceService(
          preferences,
          supported: true,
          clientFactory: () => client,
          now: () => start.add(time.elapsed),
        )..start();
        service.setActivity(search);
        service.setActivity(details);
        time.flushMicrotasks();
        expect(client.sent, isEmpty);
        client.connecting!.complete();
        time.elapse(Duration.zero);
        expect(service.status, DiscordPresenceStatus.connected);
        expect(client.sent, [(details, start)]);

        service.setActivity(search);
        time.elapse(const Duration(seconds: 4));
        expect(client.sent, hasLength(1));
        service.setActivity(
          const DiscordActivity(details: 'Выбирает серию', state: 'Фрирен'),
        );
        time.elapse(const Duration(seconds: 1));
        expect(client.sent.last.$1.details, 'Выбирает серию');
        expect(client.sent.last.$2, start);
        expect(client.sent, hasLength(2));
        service.dispose();
        time.flushMicrotasks();
        expect(time.pendingTimers, isEmpty);
      });
    },
  );

  test(
    'returning to the published page cancels an unnecessary queued update',
    () {
      fakeAsync((time) {
        final client = _Client();
        final service = DiscordPresenceService(
          preferences,
          supported: true,
          clientFactory: () => client,
          now: () => start.add(time.elapsed),
        )..start();
        time.elapse(Duration.zero);
        final initial = service.activity;
        service.setActivity(search);
        service.setActivity(initial);
        time.elapse(const Duration(seconds: 10));
        expect(client.sent, hasLength(1));
        service.dispose();
        time.flushMicrotasks();
      });
    },
  );

  test(
    'Discord opened later receives the current page without resetting time',
    () {
      fakeAsync((time) {
        final first = _Client()..failConnect = true;
        final second = _Client();
        final clients = [first, second].iterator;
        final service = DiscordPresenceService(
          preferences,
          supported: true,
          clientFactory: () {
            clients.moveNext();
            return clients.current;
          },
          now: () => start.add(time.elapsed),
        )..start();
        time.elapse(Duration.zero);
        expect(service.status, DiscordPresenceStatus.waiting);
        expect(first.operations, ['connect', 'close']);
        service.setActivity(details);
        time.elapse(const Duration(seconds: 15));
        expect(service.status, DiscordPresenceStatus.connected);
        expect(second.sent, [(details, start)]);
        service.dispose();
        time.flushMicrotasks();
      });
    },
  );

  test(
    'disable clears after an in-flight publication and persists locally',
    () {
      fakeAsync((time) {
        final client = _Client()..publishing = Completer<void>();
        final service = DiscordPresenceService(
          preferences,
          supported: true,
          clientFactory: () => client,
        )..start();
        time.elapse(Duration.zero);
        unawaited(service.setEnabled(false));
        time.flushMicrotasks();
        expect(service.status, DiscordPresenceStatus.disabled);
        expect(client.operations, ['connect', 'publish']);
        client.publishing!.complete();
        time.flushMicrotasks();
        expect(client.operations, ['connect', 'publish', 'clear', 'close']);
        service.setActivity(details);
        time.elapse(const Duration(minutes: 1));
        expect(client.sent, hasLength(1));
        expect(
          preferences.getBool(DiscordPresenceService.preferenceKey),
          isFalse,
        );
        final restored = DiscordPresenceService(preferences, supported: true);
        expect(restored.enabled, isFalse);
        restored.dispose();
        service.dispose();
        time.flushMicrotasks();
        expect(time.pendingTimers, isEmpty);
      });
    },
  );

  test('disable during connection ignores a late READY event', () {
    fakeAsync((time) {
      final client = _Client()..connecting = Completer<void>();
      final service = DiscordPresenceService(
        preferences,
        supported: true,
        clientFactory: () => client,
      )..start();
      time.flushMicrotasks();
      unawaited(service.setEnabled(false));
      time.flushMicrotasks();
      client.connecting!.complete();
      time.elapse(const Duration(seconds: 30));
      expect(client.sent, isEmpty);
      expect(service.status, DiscordPresenceStatus.disabled);
      expect(client.operations, ['connect', 'clear', 'close']);
      service.dispose();
      time.flushMicrotasks();
    });
  });

  test('disconnect coalesces changes and reconnects with fresh client', () {
    fakeAsync((time) {
      final first = _Client();
      final second = _Client();
      var attempts = 0;
      final service = DiscordPresenceService(
        preferences,
        supported: true,
        clientFactory: () => attempts++ == 0 ? first : second,
        now: () => start.add(time.elapsed),
      )..start();
      time.elapse(Duration.zero);
      first.controller.add(DiscordRpcEvent.disconnected);
      time.flushMicrotasks();
      service.setActivity(details);
      time.elapse(const Duration(seconds: 15));
      expect(second.sent, [(details, start)]);
      expect(first.operations.last, 'close');
      service.dispose();
      time.flushMicrotasks();
    });
  });

  test('connection timeout and factory failures retry without escaping', () {
    fakeAsync((time) {
      final client = _Client()..connecting = Completer<void>();
      var attempts = 0;
      final service = DiscordPresenceService(
        preferences,
        supported: true,
        clientFactory: () {
          if (attempts++ == 0) throw StateError('IPC initialization failed');
          return client;
        },
      )..start();
      time.elapse(Duration.zero);
      expect(service.status, DiscordPresenceStatus.error);
      time.elapse(const Duration(seconds: 23));
      expect(attempts, 2);
      expect(service.status, DiscordPresenceStatus.waiting);
      expect(client.operations.last, 'close');
      service.dispose();
      time.flushMicrotasks();
      expect(time.pendingTimers, isEmpty);
    });
  });

  test(
    'failed publication reconnects with the latest activity and session',
    () {
      fakeAsync((time) {
        final first = _Client()..failPublish = true;
        final second = _Client();
        var attempts = 0;
        final service = DiscordPresenceService(
          preferences,
          supported: true,
          clientFactory: () => attempts++ == 0 ? first : second,
          now: () => start.add(time.elapsed),
        )..start();
        time.elapse(Duration.zero);
        expect(service.status, DiscordPresenceStatus.error);
        expect(first.operations, ['connect', 'publish', 'close']);
        service.setActivity(details);
        service.setActivity(search);
        time.elapse(const Duration(seconds: 15));
        expect(second.sent, [(search, start)]);
        service.dispose();
        time.flushMicrotasks();
        expect(time.pendingTimers, isEmpty);
      });
    },
  );

  test('a timed-out publication cannot block cleanup or reconnection', () {
    fakeAsync((time) {
      final first = _Client()..publishing = Completer<void>();
      final second = _Client();
      var attempts = 0;
      final service = DiscordPresenceService(
        preferences,
        supported: true,
        clientFactory: () => attempts++ == 0 ? first : second,
        now: () => start.add(time.elapsed),
      )..start();
      time.elapse(const Duration(seconds: 3));
      expect(service.status, DiscordPresenceStatus.error);
      expect(first.operations.last, 'close');
      service.setActivity(details);
      time.elapse(const Duration(seconds: 15));
      expect(second.sent, [(details, start)]);
      first.publishing!.complete();
      time.flushMicrotasks();
      expect(service.status, DiscordPresenceStatus.connected);
      service.dispose();
      time.flushMicrotasks();
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('rapid re-enable waits for the old activity to be cleared', () {
    fakeAsync((time) {
      final first = _Client()..publishing = Completer<void>();
      final second = _Client();
      var attempts = 0;
      final service = DiscordPresenceService(
        preferences,
        supported: true,
        clientFactory: () => attempts++ == 0 ? first : second,
        now: () => start.add(time.elapsed),
      )..start();
      time.elapse(Duration.zero);
      unawaited(service.setEnabled(false));
      unawaited(service.setEnabled(true));
      service.setActivity(details);
      time.flushMicrotasks();
      expect(second.operations, isEmpty);
      first.publishing!.complete();
      time.elapse(Duration.zero);
      expect(first.operations, ['connect', 'publish', 'clear', 'close']);
      expect(second.sent, [(details, start)]);
      expect(preferences.getBool(DiscordPresenceService.preferenceKey), isTrue);
      service.dispose();
      time.flushMicrotasks();
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('shutdown clears once and prevents pending updates and retry', () {
    fakeAsync((time) {
      final client = _Client();
      final service = DiscordPresenceService(
        preferences,
        supported: true,
        clientFactory: () => client,
        now: () => start.add(time.elapsed),
      )..start();
      time.elapse(Duration.zero);
      service.setActivity(details);
      var closed = false;
      unawaited(service.shutdown().then((_) => closed = true));
      time.flushMicrotasks();
      expect(closed, isTrue);
      expect(client.operations, ['connect', 'publish', 'clear', 'close']);
      unawaited(service.shutdown());
      service.setActivity(search);
      service.start();
      time.elapse(const Duration(minutes: 1));
      expect(client.operations, ['connect', 'publish', 'clear', 'close']);
      service.dispose();
      time.flushMicrotasks();
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('activity text preserves Unicode and rejects local poster URLs', () {
    final value = List.filled(150, '🎬').join();
    final text = DiscordActivity.text(value);
    expect(text.length, lessThanOrEqualTo(128));
    expect(text, isNot(contains('\ufffd')));
    expect(text.endsWith('…'), isTrue);
    expect(DiscordActivity.text('  Фрирен\nсерия\x00  '), 'фрирен серия');
    expect(
      const DiscordActivity(
        details: 'a',
        state: 'b',
        posterUrl: 'file:///home/user/poster.png',
      ).imageUrl,
      isNull,
    );
    expect(
      const DiscordActivity(
        details: 'a',
        state: 'b',
        posterUrl: 'https://example.com/poster.png',
      ).imageUrl,
      'https://example.com/poster.png',
    );
  });

  test('player states identify episode, translation, pause and completion', () {
    final playing = DiscordActivity.playback(
      title: 'Фрирен',
      episode: 2,
      voice: 'AniLibria',
    );
    expect(playing.watching, isTrue);
    expect(playing.details, 'фрирен');
    expect(playing.state, contains('2'));
    expect(playing.state, contains('anilibria'));
    expect(
      playing.state,
      contains(DiscordActivity.text(DiscordMessages.playing)),
    );
    expect(
      DiscordActivity.playback(title: 'Фрирен', paused: true).state,
      DiscordActivity.text(DiscordMessages.paused),
    );
    expect(
      DiscordActivity.playback(title: 'Фрирен', buffering: true).state,
      DiscordActivity.text(DiscordMessages.buffering),
    );
    expect(
      DiscordActivity.playback(title: 'Фрирен', completed: true).state,
      DiscordActivity.text(DiscordMessages.completed),
    );
    expect(
      DiscordActivity.forRoute(Uri.parse('/search?q=private')).state,
      DiscordActivity.text(DiscordMessages.search.state),
    );
  });
}
