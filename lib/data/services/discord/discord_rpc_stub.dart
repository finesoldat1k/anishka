import 'package:anishka/data/services/discord/discord_rpc_client.dart';

bool get discordRpcSupported => false;
DiscordRpcClient createDiscordRpcClient() =>
    throw UnsupportedError('Discord IPC requires a desktop application.');
