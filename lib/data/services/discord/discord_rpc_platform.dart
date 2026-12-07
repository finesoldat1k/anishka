import 'package:anishka/data/services/discord/discord_rpc_client.dart';
import 'package:anishka/data/services/discord/discord_rpc_stub.dart'
    if (dart.library.io) 'package:anishka/data/services/discord/discord_rpc_native.dart'
    as platform;

bool get discordRpcSupported => platform.discordRpcSupported;
DiscordRpcClient createDiscordRpcClient() => platform.createDiscordRpcClient();
