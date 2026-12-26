import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

double episodeCardExtent(BuildContext context, {required bool compact}) {
  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
  return (compact ? 68 : 78) * scale.clamp(1.0, double.infinity);
}

/// Episode row shared by the episodes page and the in-player picker.
///
/// The current episode gets a subtle purple tint instead of a full accent
/// fill, so the list stays readable while the active item is still obvious.
class EpisodeCard extends StatefulWidget {
  const EpisodeCard({
    super.key,
    required this.episode,
    required this.current,
    this.watched = false,
    required this.compact,
    required this.onTap,
    this.currentLabel = 'сейчас',
  });

  final AnimeEpisode episode;
  final bool current;
  final bool watched;
  final bool compact;
  final VoidCallback? onTap;
  final String currentLabel;

  @override
  State<EpisodeCard> createState() => _EpisodeCardState();
}

class _EpisodeCardState extends State<EpisodeCard>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  late final AnimationController _pressController;
  late final Animation<double> _pressAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      duration: const Duration(milliseconds: 100),
      vsync: this,
    );
    _pressAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) {
    if (widget.onTap != null) {
      _pressController.forward();
      setState(() => _pressed = true);
    }
  }

  void _handleTapUp(TapUpDetails _) {
    _pressController.reverse();
    setState(() => _pressed = false);
  }

  void _handleTapCancel() {
    _pressController.reverse();
    setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final episode = widget.episode;
    final enabled = widget.onTap != null;
    final currentTone = AppColors.planned;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) {
        setState(() => _hovered = false);
        if (_pressed) {
          _pressController.reverse();
          setState(() => _pressed = false);
        }
      },
      child: ScaleTransition(
        scale: _pressAnimation,
        child: Material(
          color: Colors.transparent,
          child: AppInkWell(
            onTap: widget.onTap,
            onTapDown: _handleTapDown,
            onTapUp: _handleTapUp,
            onTapCancel: _handleTapCancel,
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              height: episodeCardExtent(context, compact: widget.compact),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: widget.current
                    ? currentTone.withValues(alpha: 0.10)
                    : _hovered
                    ? AppColors.surfaceHigh
                    : AppColors.surface.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: widget.current
                      ? currentTone.withValues(alpha: 0.38)
                      : _hovered
                      ? AppColors.planned.withValues(alpha: 0.32)
                      : AppColors.border,
                ),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.compact ? 12 : 16,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width:
                          (widget.compact ? 32 : 42) *
                          (MediaQuery.textScalerOf(context).scale(14) / 14)
                              .clamp(1.0, double.infinity),
                      child: Text(
                        episode.ordinal.toString().padLeft(2, '0'),
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontWeight: FontWeight.w600,
                          fontSize: widget.compact ? 14 : 16,
                          letterSpacing: -0.4,
                          color: widget.current
                              ? currentTone
                              : _hovered
                              ? AppColors.text
                              : AppColors.textMuted,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            episode.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.display,
                              fontWeight: FontWeight.w500,
                              fontSize: widget.compact ? 12.5 : 14,
                              letterSpacing: -0.2,
                              color: !enabled
                                  ? AppColors.textFaint
                                  : AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          DefaultTextStyle(
                            style: TextStyle(
                              fontFamily: AppFonts.body,
                              fontSize: 10.5,
                              color: AppColors.textFaint,
                            ),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 2,
                              children: [
                                if (widget.watched)
                                  Text(
                                    'просмотрено',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.success,
                                    ),
                                  )
                                else
                                  Text('серия ${episode.ordinal}'),
                                if (episode.duration != null)
                                  Text(formatDuration(episode.duration!)),
                                if (widget.current)
                                  Text(
                                    widget.currentLabel,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: currentTone,
                                    ),
                                  ),
                                if (!enabled) const Text('недоступно'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.watched) ...[
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'просмотрено',
                        child: AppIcon(
                          AppIcons.checkCircle,
                          size: widget.compact ? 19 : 22,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                    const SizedBox(width: 10),
                    AnimatedOpacity(
                      opacity: enabled && _hovered ? 1 : 0.72,
                      duration: const Duration(milliseconds: 170),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 170),
                        width: widget.compact ? 32 : 36,
                        height: widget.compact ? 32 : 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: enabled && _hovered
                              ? AppColors.planned.withValues(alpha: 0.22)
                              : Colors.white.withValues(alpha: 0.08),
                          border: Border.all(
                            color: enabled && _hovered
                                ? AppColors.planned.withValues(alpha: 0.6)
                                : Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: AppIcon(
                          AppIcons.play,
                          size: widget.compact ? 17 : 19,
                          color: enabled
                              ? (_hovered
                                    ? AppColors.planned
                                    : AppColors.textSoft)
                              : AppColors.textFaint,
                        ),
                      ),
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
