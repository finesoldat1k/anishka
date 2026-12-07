import 'dart:async';

import 'package:anishka/config/discord_config.dart';
import 'package:anishka/config/discord_messages.dart';
import 'package:anishka/data/services/discord/discord_presence_service.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

Future<bool> _openDiscord(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class DiscordSettingsCard extends StatefulWidget {
  const DiscordSettingsCard({super.key, this.open = _openDiscord});
  final Future<bool> Function(Uri) open;

  @override
  State<DiscordSettingsCard> createState() => _DiscordSettingsCardState();
}

class _DiscordSettingsCardState extends State<DiscordSettingsCard> {
  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _join() async {
    try {
      if (await widget.open(Uri.parse(DiscordConfig.inviteUrl))) return;
    } catch (_) {
      // Keep a usable invitation even when no browser handler is available.
    }
    _notice(DiscordMessages.openFailed);
  }

  Future<void> _copyInvite() async {
    try {
      await Clipboard.setData(
        const ClipboardData(text: DiscordConfig.inviteUrl),
      );
      _notice(DiscordMessages.inviteCopied);
    } catch (_) {
      _notice(DiscordMessages.copyFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final presence = context.watch<DiscordPresenceService?>();
    final supported = presence?.supported == true;
    return PreferenceCard(
      title: DiscordMessages.communityTitle,
      subtitle: DiscordMessages.communitySubtitle,
      icon: AppIcons.discordLogo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            DiscordMessages.communityDescription,
            style: preferenceHintStyle.copyWith(color: AppColors.textSoft),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('discord-join'),
                onPressed: _join,
                icon: const AppIcon(AppIcons.discordLogo, size: 18),
                label: const Text(DiscordMessages.joinButton),
              ),
              OutlinedButton.icon(
                key: const ValueKey('discord-copy-invite'),
                onPressed: _copyInvite,
                icon: const AppIcon(AppIcons.link, size: 16),
                label: const Text(DiscordMessages.copyButton),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Divider(),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DiscordMessages.activityLabel,
                      style: TextStyle(
                        color: AppColors.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      supported
                          ? DiscordMessages.activityDescription
                          : DiscordMessages.supportedPlatforms,
                      style: preferenceHintStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Semantics(
                label: DiscordMessages.activityLabel,
                child: Switch.adaptive(
                  key: const ValueKey('discord-presence-switch'),
                  value: supported && presence!.enabled,
                  onChanged: supported
                      ? (value) => unawaited(presence!.setEnabled(value))
                      : null,
                  activeThumbColor: AppColors.planned,
                  activeTrackColor: AppColors.planned.withValues(alpha: .3),
                ),
              ),
            ],
          ),
          if (supported) ...[
            const SizedBox(height: 10),
            Text(switch (presence!.status) {
              DiscordPresenceStatus.connected => DiscordMessages.connected,
              DiscordPresenceStatus.connecting => DiscordMessages.connecting,
              DiscordPresenceStatus.waiting => DiscordMessages.waiting,
              DiscordPresenceStatus.disabled => DiscordMessages.disabled,
              DiscordPresenceStatus.error =>
                presence.enabled
                    ? DiscordMessages.updateFailed
                    : DiscordMessages.saveFailed,
              DiscordPresenceStatus.unsupported => DiscordMessages.unsupported,
            }, style: preferenceHintStyle),
          ],
        ],
      ),
    );
  }
}
