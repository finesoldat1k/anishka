// Run with an isolated XDG_RUNTIME_DIR; never connects to a real Discord user.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anishka/config/discord_config.dart';
import 'package:anishka/config/discord_messages.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/discord/discord_rpc_client.dart';
import 'package:anishka/data/services/discord/discord_rpc_native.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _frame(int opcode, Object data) {
  final payload = utf8.encode(jsonEncode(data));
  final header = ByteData(8)
    ..setUint32(0, opcode, Endian.little)
    ..setUint32(4, payload.length, Endian.little);
  return Uint8List.fromList([...header.buffer.asUint8List(), ...payload]);
}

Stream<(int, Map<String, dynamic>)> _frames(Socket socket) async* {
  var pending = <int>[];
  await for (final chunk in socket) {
    pending.addAll(chunk);
    while (pending.length >= 8) {
      final header = ByteData.sublistView(
        Uint8List.fromList(pending.sublist(0, 8)),
      );
      final opcode = header.getUint32(0, Endian.little);
      final length = header.getUint32(4, Endian.little);
      if (pending.length < length + 8) break;
      final payload = jsonDecode(
        utf8.decode(pending.sublist(8, length + 8)),
      ) as Map<String, dynamic>;
      pending = pending.sublist(length + 8);
      yield (opcode, payload);
    }
  }
}

Future<(int, Map<String, dynamic>)> _next(
  StreamIterator<(int, Map<String, dynamic>)> packets,
) async {
  expect(await packets.moveNext().timeout(const Duration(seconds: 5)), isTrue);
  return packets.current;
}

void main() {
  test('native IPC handshakes, publishes, pongs, clears and contains malformed responses', () async {
    expect(Platform.isLinux, isTrue);
    expect(
      Platform.environment['ANISHKA_DISCORD_IPC_TEST'],
      '1',
      reason: 'Use the isolated IPC probe command from the developer guide.',
    );
    final directory = Platform.environment['XDG_RUNTIME_DIR'];
    expect(directory, isNotNull);
    final socketPath = '$directory/discord-ipc-0';
    final server = await ServerSocket.bind(
      InternetAddress(socketPath, type: InternetAddressType.unix),
      0,
    );
    final accepted = server.first;
    final client = createDiscordRpcClient();
    final events = <DiscordRpcEvent>[];
    final error = Completer<void>();
    final subscription = client.events.listen((event) {
      events.add(event);
      if (event == DiscordRpcEvent.error && !error.isCompleted) {
        error.complete();
      }
    });
    Socket? socket;
    StreamIterator<(int, Map<String, dynamic>)>? packets;
    try {
      final connecting = client.connect();
      socket = await accepted.timeout(const Duration(seconds: 5));
      packets = StreamIterator(_frames(socket));
      final handshake = await _next(packets);
      expect(handshake.$1, 0);
      expect(handshake.$2, {'v': 1, 'client_id': DiscordConfig.applicationId});

      final ready = _frame(1, {
        'cmd': 'DISPATCH',
        'evt': 'READY',
        'data': {
          'v': 1,
          'user': {'id': '1', 'username': 'local-test'},
        },
      });
      // Fragment the frame across writes to exercise actual socket framing.
      socket.add(ready.sublist(0, 5));
      await socket.flush();
      socket.add(ready.sublist(5));
      await socket.flush();
      await connecting.timeout(const Duration(seconds: 5));
      for (var index = 0; index < 3; index++) {
        expect((await _next(packets)).$2['cmd'], 'SUBSCRIBE');
      }

      final start = DateTime.utc(2026, 12, 7, 12);
      final activity = DiscordActivity.playback(
        title: 'Провожающая в последний путь Фрирен',
        episode: 3,
        voice: 'AniLibria',
        paused: true,
        posterUrl: 'https://example.com/frieren.png',
      );
      await client.publish(activity, start);
      final command = (await _next(packets)).$2;
      expect(command['cmd'], 'SET_ACTIVITY');
      final args = command['args'] as Map;
      expect(args['pid'], greaterThan(0));
      final payload = args['activity'] as Map;
      expect(payload['type'], 3);
      expect(payload['status_display_type'], 2);
      expect(payload['details'], activity.details);
      expect(payload['state'], activity.state);
      expect(payload['state'], contains('3'));
      expect(payload['state'], contains('anilibria'));
      expect(payload['timestamps'], {
        'start': start.millisecondsSinceEpoch ~/ 1000,
      });
      expect(
        payload['assets']['large_image'],
        'https://example.com/frieren.png',
      );
      expect(payload['buttons'][0]['url'], DiscordConfig.inviteUrl);
      expect(
        payload['buttons'][0]['label'],
        DiscordActivity.text(DiscordMessages.communityButton, maxLength: 32),
      );
      expect(payload['assets']['large_text'], activity.details);
      expect(payload['assets']['small_image'], DiscordConfig.logoUrl);
      expect(payload.containsKey('secrets'), isFalse);

      // Returning from playback replaces the poster and title, while keeping
      // the application session timer and exposing the current section.
      final catalog = DiscordActivity.catalog();
      await client.publish(catalog, start);
      final browsing = (await _next(packets)).$2['args']['activity'] as Map;
      expect(browsing['type'], 0);
      expect(browsing['status_display_type'], 1);
      expect(browsing['details'], catalog.details);
      expect(browsing['state'], catalog.state);
      expect(browsing['timestamps'], payload['timestamps']);
      expect(browsing['assets']['large_image'], DiscordConfig.logoUrl);
      expect(browsing['assets'].containsKey('small_image'), isFalse);

      socket.add(_frame(3, {'nonce': 'ping'}));
      await socket.flush();
      final pong = await _next(packets);
      expect(pong.$1, 4);
      expect(pong.$2, {'nonce': 'ping'});

      await client.clear();
      final cleared = (await _next(packets)).$2;
      expect(cleared['cmd'], 'SET_ACTIVITY');
      expect(cleared['args']['activity'], isNull);

      // A malformed Discord response must become an optional-integration error,
      // not an unhandled asynchronous exception in the Flutter application.
      socket.add(_frame(1, ['malformed response']));
      await socket.flush();
      await error.future.timeout(const Duration(seconds: 5));
      expect(events, contains(DiscordRpcEvent.error));
    } finally {
      await subscription.cancel();
      await client.close();
      await packets?.cancel();
      socket?.destroy();
      await server.close();
      final file = File(socketPath);
      if (await file.exists()) await file.delete();
    }
  });
}
