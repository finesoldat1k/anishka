import 'package:material_ui/material_ui.dart';

import '../../../core/models/anime_card_item.dart';
import '../../../core/models/shikimori_anime.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../ui/icons/app_icons.dart';
import '../../../ui/widgets/app_image.dart';
import '../../../ui/widgets/app_ink_well.dart';
import '../../../ui/widgets/skeleton.dart';

/// List tile for related releases with description snippet and larger poster.
class RelatedCard extends StatefulWidget {
  const RelatedCard({
    super.key,
    required this.anime,
    required this.onTap,
    required this.compact,
    required this.loadDescription,
  });

  final ShikimoriAnime anime;
  final VoidCallback onTap;
  final bool compact;
  final Future<String?> Function() loadDescription;

  @override
  State<RelatedCard> createState() => _RelatedCardState();
}

class _RelatedCardState extends State<RelatedCard>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  String? _descriptionSnippet;
  bool _descriptionLoading = true;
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
    _loadDescription();
  }

  Future<void> _loadDescription() async {
    final animeId = widget.anime.id;
    try {
      final description = await widget.loadDescription();
      if (!mounted || widget.anime.id != animeId) return;
      setState(() {
        _descriptionSnippet = description;
        _descriptionLoading = false;
      });
    } catch (_) {
      if (mounted && widget.anime.id == animeId) {
        setState(() => _descriptionLoading = false);
      }
    }
  }

  @override
  void didUpdateWidget(covariant RelatedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.anime.id == widget.anime.id) return;
    _descriptionSnippet = null;
    _descriptionLoading = true;
    _loadDescription();
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) {
    _pressController.forward();
    setState(() => _pressed = true);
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
    final anime = widget.anime;
    final adapter = AnimeCardAdapter(anime);
    final year = adapter.year;
    final episodeCount = adapter.episodeCount;
    final score = adapter.score;
    final statusLabel = adapter.statusLabel;
    final posterUrl = adapter.posterUrl;
    final displayTitle = adapter.displayTitle;

    final descriptionSnippet = _descriptionSnippet;

    final posterWidth = widget.compact ? 100.0 : 120.0;
    final posterHeight = posterWidth * 1.5;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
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
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.all(widget.compact ? 10 : 12),
              decoration: BoxDecoration(
                color: _hovered
                    ? AppColors.surfaceHigh
                    : AppColors.surface.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _hovered ? AppColors.borderStrong : AppColors.border,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: posterWidth,
                    height: posterHeight,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AppImage(
                        url: posterUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: posterWidth.round() * 2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.display,
                            fontWeight: FontWeight.w500,
                            fontSize: widget.compact ? 13.5 : 15,
                            height: 1.25,
                            letterSpacing: -0.25,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            if (score != null && score > 0) ...[
                              AppIcon(
                                AppIcons.star,
                                size: 13,
                                color: AppColors.gold,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                formatScore(score),
                                style: TextStyle(
                                  fontFamily: AppFonts.body,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSoft,
                                ),
                              ),
                              const SizedBox(width: 9),
                            ],
                            Expanded(
                              child: Text(
                                [
                                  if (year != null) '$year',
                                  if (episodeCount != null && episodeCount > 0)
                                    '$episodeCount сер.',
                                  if (statusLabel.isNotEmpty) statusLabel,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppFonts.body,
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_descriptionLoading) ...[
                          const SizedBox(height: 8),
                          const SkeletonRegion(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SkeletonLine(height: 9),
                                SizedBox(height: 6),
                                SkeletonLine(fraction: 0.88, height: 9),
                                SizedBox(height: 6),
                                SkeletonLine(fraction: 0.6, height: 9),
                              ],
                            ),
                          ),
                        ] else if (descriptionSnippet != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            descriptionSnippet,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.body,
                              fontSize: widget.compact ? 11.5 : 12.5,
                              height: 1.5,
                              color: AppColors.textSoft.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  AppIcon(
                    AppIcons.caretRight,
                    size: 20,
                    color: AppColors.textFaint,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
