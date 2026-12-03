import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/embed_frame.dart';
import 'package:anishka/ui/player/widgets/player_buttons.dart';
import 'package:anishka/ui/player/widgets/player_voice_label.dart';
import 'package:material_ui/material_ui.dart';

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
