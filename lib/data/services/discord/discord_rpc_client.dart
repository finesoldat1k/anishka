import 'package:anishka/data/models/discord_activity.dart';

enum DiscordRpcEvent { disconnected, error }

/// One IPC connection. A failed connection is disposed, then recreated on retry.
abstract interface class DiscordRpcClient {
  Stream<DiscordRpcEvent> get events;
  Future<void> connect();
  Future<void> publish(DiscordActivity activity, DateTime startedAt);
  Future<void> clear();
  Future<void> close();
}
