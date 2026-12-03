import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart' show AppFonts;
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

class TrailerCard extends StatelessWidget {
  const TrailerCard({
    super.key,
    required this.youtubeId,
    required this.thumbnail,
    required this.title,
    required this.width,
    required this.compact,
    required this.playing,
    required this.onPlay,
    required this.onPause,
    this.controller,
  });

  final String youtubeId;
  final String? thumbnail;
  final String title;
  final double width;
  final bool compact;
  final bool playing;
  final VoidCallback onPlay;
  final VoidCallback onPause;
  final VideoController? controller;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: AppInkWell(
        label: playing ? 'приостановить трейлер' : 'смотреть трейлер',
        onTap: playing ? onPause : onPlay,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Video player or thumbnail
                if (playing && controller != null)
                  Video(controller: controller!)
                else if (thumbnail != null && thumbnail!.isNotEmpty)
                  AppImage(
                    url: thumbnail!,
                    fit: BoxFit.cover,
                    memCacheWidth: (width * 2).round(),
                  )
                else
                  AppImage(
                    url: 'https://img.youtube.com/vi/$youtubeId/hqdefault.jpg',
                    fit: BoxFit.cover,
                    memCacheWidth: (width * 2).round(),
                  ),
                // Dark overlay
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.35),
                        Colors.black.withValues(alpha: playing ? 0.2 : 0.85),
                      ],
                      stops: const [0, 0.5, 1],
                    ),
                  ),
                ),
                // Play/Pause button
                Center(
                  child: Container(
                    width: compact ? 56 : 72,
                    height: compact ? 56 : 72,
                    decoration: BoxDecoration(
                      color: AppColors.planned.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.planned.withValues(alpha: 0.4),
                          blurRadius: 16,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: AppIcon(
                      playing ? AppIcons.pause : AppIcons.play,
                      size: compact ? 24 : 30,
                      color: Colors.white,
                    ),
                  ),
                ),
                // Title at bottom
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Padding(
                    padding: EdgeInsets.all(compact ? 10 : 14),
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        fontWeight: FontWeight.w500,
                        fontSize: compact ? 11.5 : 13,
                        color: Colors.white.withValues(alpha: 0.9),
                        shadows: const [
                          Shadow(
                            color: Colors.black54,
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
