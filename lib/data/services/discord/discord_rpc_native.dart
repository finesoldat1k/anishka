import 'dart:async';
import 'dart:io';

import 'package:anishka/config/discord_config.dart';
import 'package:anishka/config/discord_messages.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/discord/discord_rpc_client.dart';
import 'package:dart_discord_presence/dart_discord_presence.dart' as rpc;

bool get discordRpcSupported => Platform.isLinux || Platform.isWindows;
DiscordRpcClient createDiscordRpcClient() => _DesktopDiscordRpcClient();

class _DesktopDiscordRpcClient implements DiscordRpcClient {
  final _rpc = rpc.DiscordRPC();
  final _events = StreamController<DiscordRpcEvent>.broadcast();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  bool _closed = false;

  @override
  Stream<DiscordRpcEvent> get events => _events.stream;

  void _event(DiscordRpcEvent event) {
    if (!_closed) _events.add(event);
  }

  @override
  Future<void> connect() {
    final result = Completer<void>();
    // The package routes low-level transport stream errors through its zone.
    // Keep an optional Discord client failure from escaping into Flutter.
    runZonedGuarded(
      () {
        _subscriptions.addAll([
          _rpc.onDisconnected.listen(
            (_) => _event(DiscordRpcEvent.disconnected),
          ),
          _rpc.onError.listen((_) => _event(DiscordRpcEvent.error)),
        ]);
        unawaited(() async {
          try {
            await _rpc.initialize(DiscordConfig.applicationId);
            if (!result.isCompleted) result.complete();
          } catch (error, stack) {
            if (!result.isCompleted) result.completeError(error, stack);
          }
        }());
      },
      (error, stack) {
        if (!result.isCompleted) result.completeError(error, stack);
        _event(DiscordRpcEvent.error);
      },
    );
    return result.future;
  }

  @override
  Future<void> publish(DiscordActivity activity, DateTime startedAt) =>
      _rpc.setPresence(
        rpc.DiscordPresence(
          type: activity.watching
              ? rpc.DiscordActivityType.watching
              : rpc.DiscordActivityType.playing,
          details: DiscordActivity.text(activity.details),
          state: DiscordActivity.text(activity.state),
          timestamps: rpc.DiscordTimestamps.started(startedAt),
          largeAsset: rpc.DiscordAsset.fromUrl(
            activity.imageUrl ?? DiscordConfig.logoUrl,
            text: DiscordActivity.text(
              activity.imageUrl == null
                  ? DiscordMessages.appTooltip
                  : activity.watching
                  ? activity.details
                  : activity.state,
            ),
          ),
          smallAsset: activity.imageUrl == null
              ? null
              : rpc.DiscordAsset.fromUrl(
                  DiscordConfig.logoUrl,
                  text: DiscordActivity.text(DiscordMessages.appTooltip),
                ),
          statusDisplayType: activity.watching
              ? rpc.DiscordStatusDisplayType.details
              : rpc.DiscordStatusDisplayType.state,
          buttons: [
            rpc.DiscordButton(
              label: DiscordActivity.text(
                DiscordMessages.communityButton,
                maxLength: 32,
              ),
              url: DiscordConfig.inviteUrl,
            ),
          ],
        ),
      );

  @override
  Future<void> clear() async {
    if (!_closed && _rpc.isConnected) await _rpc.clearPresence();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _rpc.dispose();
    await _events.close();
  }
}
