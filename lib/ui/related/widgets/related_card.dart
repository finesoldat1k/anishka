import 'package:anishka/data/models/anime_card_item.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/related/widgets/related_info.dart';
import 'package:material_ui/material_ui.dart';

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
    final adapter = AnimeCardAdapter(widget.anime);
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
                        url: adapter.posterUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: posterWidth.round() * 2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: RelatedInfo(
                      anime: adapter,
                      compact: widget.compact,
                      description: _descriptionSnippet,
                      loading: _descriptionLoading,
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
