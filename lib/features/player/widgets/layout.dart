import 'package:material_ui/material_ui.dart';

import 'package:anishka/ui/icons/app_icons.dart';

import '../../../core/models/voiceover.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/widgets/embed_frame.dart';
import 'buttons.dart';
import 'player_surface.dart';
import 'voice_label.dart';

/// Layout for provider-embedded playback.
///
/// The iframe sits below a solid header instead of under a translucent
/// overlay: HTML platform views are rendered by the browser above Flutter's
/// canvas, so stacking controls on top of them is unreliable.
class PlayerEmbedScaffold extends StatelessWidget {
  const PlayerEmbedScaffold({
    super.key,
    required this.title,
    required this.voice,
    required this.episodeLabel,
    required this.playerLabel,
    required this.embedUrl,
    required this.onBack,
    required this.onEpisodes,
  });

  final String title;
  final VoiceoverInfo? voice;
  final String episodeLabel;
  final String playerLabel;
  final String embedUrl;
  final VoidCallback onBack;
  final VoidCallback onEpisodes;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 640;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(
        children: [
          ColoredBox(
            color: AppColors.background,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    PlayerControlButton(
                      tooltip: 'назад',
                      icon: AppIcons.arrowLeft,
                      onPressed: onBack,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.display,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              letterSpacing: -0.3,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 3),
                          PlayerVoiceLabel(
                            label: episodeLabel,
                            voice: voice,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                    if (playerLabel.isNotEmpty && !compact) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          playerLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    PlayerControlButton(
                      icon: AppIcons.filmStrip,
                      tooltip: 'выбрать серию',
                      onPressed: onEpisodes,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: EmbedFrame(url: embedUrl, title: title),
          ),
        ],
      ),
    );
  }
}

/// Top navigation for the native and browser video players.
class PlayerTopBar extends StatelessWidget {
  const PlayerTopBar({
    super.key,
    required this.voice,
    required this.onBack,
    required this.visible,
    required this.onActivity,
    required this.compact,
    required this.title,
    required this.episodeLabel,
    required this.quality,
    required this.qualities,
    required this.onQuality,
    required this.onEpisodes,
    required this.onSettings,
    required this.onTracks,
  });

  final bool visible;
  final VoiceoverInfo? voice;
  final VoidCallback onBack;
  final VoidCallback onActivity;
  final bool compact;
  final String title;
  final String episodeLabel;
  final String quality;
  final List<String> qualities;
  final VoidCallback onQuality;
  final VoidCallback onEpisodes;
  final VoidCallback onSettings;
  final VoidCallback onTracks;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        child: IgnorePointer(
          ignoring: !visible,
          child: PlayerControlPanel(
            key: const ValueKey('player-top-panel'),
            onActivity: onActivity,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xB3000000),
                    Color(0x59000000),
                    Color(0x00000000),
                  ],
                  stops: [0, 0.5, 1],
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: SafeArea(
                bottom: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PlayerControlButton(
                      tooltip: 'назад',
                      icon: AppIcons.arrowLeft,
                      onPressed: onBack,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppFonts.display,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              height: 1.25,
                              letterSpacing: -0.3,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          PlayerVoiceLabel(label: episodeLabel, voice: voice),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (qualities.isNotEmpty) ...[
                      PlayerControlButton(
                        tooltip: 'качество',
                        icon: AppIcons.highDefinition,
                        label: compact ? null : playerQualityLabel(quality),
                        onPressed: onQuality,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (!compact) ...[
                      PlayerControlButton(
                        icon: AppIcons.subtitles,
                        tooltip: 'аудио и субтитры',
                        onPressed: onTracks,
                      ),
                      const SizedBox(width: 8),
                    ],
                    PlayerControlButton(
                      icon: AppIcons.gear,
                      tooltip: 'настройки видео',
                      onPressed: onSettings,
                    ),
                    const SizedBox(width: 8),
                    PlayerControlButton(
                      icon: AppIcons.filmStrip,
                      tooltip: 'выбрать серию',
                      onPressed: onEpisodes,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String playerQualityLabel(String quality) => switch (quality) {
  'auto' => 'авто',
  'embed' => 'embed',
  _ => '${quality}p',
};
