import 'package:material_ui/material_ui.dart';

import '../../../core/models/voiceover.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/icons/app_icons.dart';
import 'buttons.dart';
import 'player_surface.dart';
import 'quality.dart' show playerQualityLabel;
import 'voice_label.dart';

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
