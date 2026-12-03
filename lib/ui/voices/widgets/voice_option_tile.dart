import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:anishka/ui/voices/widgets/voice_option_details.dart';
import 'package:material_ui/material_ui.dart';

class VoiceOptionTile extends StatefulWidget {
  const VoiceOptionTile({
    super.key,
    required this.source,
    required this.current,
    required this.lastEpisode,
    required this.compact,
    required this.onTap,
  });

  final AnimeSource source;
  final bool current;
  final int? lastEpisode;
  final bool compact;
  final VoidCallback onTap;

  @override
  State<VoiceOptionTile> createState() => _VoiceOptionTileState();
}

class _VoiceOptionTileState extends State<VoiceOptionTile>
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
    final voice = widget.source.voiceover;
    final tone = widget.current ? AppColors.planned : AppColors.accent;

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
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 13 : 16,
                vertical: widget.compact ? 12 : 14,
              ),
              decoration: BoxDecoration(
                color: widget.current
                    ? tone.withValues(alpha: 0.07)
                    : _hovered
                    ? AppColors.surfaceHigh
                    : AppColors.surface.withValues(alpha: 0.74),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: widget.current
                      ? tone.withValues(alpha: 0.42)
                      : _hovered
                      ? AppColors.borderStrong
                      : AppColors.border,
                ),
              ),
              child: Row(
                children: [
                  VoiceAvatar(
                    title: voice.title,
                    logoUrl: voice.logoUrl,
                    source: voice.source,
                    size: widget.compact ? 46 : 52,
                  ),
                  SizedBox(width: widget.compact ? 13 : 16),
                  Expanded(
                    child: VoiceOptionDetails(
                      source: widget.source,
                      current: widget.current,
                      lastEpisode: widget.lastEpisode,
                      compact: widget.compact,
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedSlide(
                    offset: _hovered ? const Offset(0.16, 0) : Offset.zero,
                    duration: const Duration(milliseconds: 170),
                    curve: Curves.easeOutCubic,
                    child: AppIcon(
                      AppIcons.caretRight,
                      size: 20,
                      color: _hovered || widget.current
                          ? AppColors.textSoft
                          : AppColors.textFaint,
                    ),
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
