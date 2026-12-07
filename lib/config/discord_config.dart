/// Public application identifiers; Rich Presence does not use a bot token.
abstract final class DiscordConfig {
  static const applicationId = String.fromEnvironment(
    'DISCORD_APPLICATION_ID',
    defaultValue: '1579522094113488907',
  );
  static const serverId = '1577636058739384360';
  static const inviteUrl = 'https://discord.com/invite/rnETzBpX';
  static const logoUrl =
      'https://raw.githubusercontent.com/finesoldat1k/anishka/main/assets/branding/logo.png';
}
