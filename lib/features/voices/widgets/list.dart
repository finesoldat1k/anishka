import 'package:material_ui/material_ui.dart';

import '../../../core/models/anime_source.dart';
import '../../../core/models/translation.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../ui/icons/app_icons.dart';
import '../../../ui/widgets/app_ink_well.dart';
import '../../../ui/widgets/voice_avatar.dart';

class VoiceSourceLibraryCard extends StatelessWidget {
  const VoiceSourceLibraryCard({
    super.key,
    required this.name,
    required this.sources,
    required this.visibleSources,
    required this.expanded,
    required this.compact,
    required this.onToggle,
    required this.itemBuilder,
  });

  final String name;
  final List<AnimeSource> sources;
  final List<AnimeSource> visibleSources;
  final bool expanded;
  final bool compact;
  final VoidCallback onToggle;
  final Widget Function(AnimeSource source) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final episodeCount = visibleSources
        .map((source) => source.episodes.length)
        .fold(0, (largest, count) => count > largest ? count : largest);
    final countLabel = visibleSources.length == sources.length
        ? '${sources.length} ${_voicesLabel(sources.length)}'
        : '${visibleSources.length} из ${sources.length} ${_voicesLabel(sources.length)}';
    final summary = episodeCount == 0
        ? countLabel
        : '$countLabel · до $episodeCount ${_episodesLabel(episodeCount)}';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: expanded
            ? AppColors.surface.withValues(alpha: 0.94)
            : AppColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: expanded ? AppColors.borderStrong : AppColors.border,
        ),
        boxShadow: expanded
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : const [],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: expanded,
            child: AppInkWell(
              key: ValueKey('source-library-header-$name'),
              label: '$name, $summary',
              selected: expanded,
              onTap: onToggle,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 13 : 16,
                  vertical: compact ? 13 : 15,
                ),
                child: Row(
                  children: [
                    VoiceAvatar(
                      title: name,
                      size: compact ? 43 : 48,
                      radius: 14,
                    ),
                    SizedBox(width: compact ? 12 : 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.display,
                              fontSize: compact ? 13 : 14,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.25,
                              height: 1.25,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.body,
                              fontSize: 11,
                              height: 1.35,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: AppIcon(
                        AppIcons.caretDown,
                        size: 19,
                        color: AppColors.textSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 210),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 13 : 16,
                        ),
                        child: const Divider(height: 1),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          compact ? 10 : 13,
                          11,
                          compact ? 10 : 13,
                          12,
                        ),
                        child: Column(
                          children: [
                            for (final (index, source)
                                in visibleSources.indexed) ...[
                              if (index > 0) const SizedBox(height: 9),
                              itemBuilder(source),
                            ],
                          ],
                        ),
                      ),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  String _voicesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'вариант';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'варианта';
    }
    return 'вариантов';
  }

  String _episodesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'серия';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'серии';
    }
    return 'серий';
  }
}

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
    final episodeCount = widget.source.episodes.length;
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              voice.title.toLowerCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppFonts.display,
                                fontWeight: FontWeight.w600,
                                fontSize: widget.compact ? 13.5 : 15,
                                letterSpacing: -0.3,
                                color: AppColors.text,
                              ),
                            ),
                            if (widget.current) ...[
                              _VoiceTag(
                                label: widget.lastEpisode == null
                                    ? 'выбрано'
                                    : 'смотрели · ${widget.lastEpisode} серия',
                                color: AppColors.planned,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          voice.subtitle.toLowerCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.body,
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 7),
                        _VoiceTranslationTags(translation: voice.translation),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 7,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _VoiceTag(
                              label: widget.source.sourceType,
                              color: AppColors.textMuted,
                            ),
                            Text(
                              '$episodeCount ${_episodesLabel(episodeCount)}',
                              style: TextStyle(
                                fontFamily: AppFonts.body,
                                fontSize: 10.5,
                                color: AppColors.textFaint,
                              ),
                            ),
                            if (voice.participants.isNotEmpty) ...[
                              Text(
                                '·',
                                style: TextStyle(
                                  color: AppColors.textFaint,
                                  fontSize: 10.5,
                                ),
                              ),
                              Text(
                                voice.participants.take(3).join(', '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppFonts.body,
                                  fontSize: 10.5,
                                  color: AppColors.textFaint,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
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

  String _episodesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'серия';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'серии';
    }
    return 'серий';
  }
}

class _VoiceTag extends StatelessWidget {
  const _VoiceTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.20)),
      ),
      child: Text(
        label.toLowerCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontWeight: FontWeight.w500,
          fontSize: 9,
          letterSpacing: 0.1,
          color: color,
        ),
      ),
    );
  }
}

class _VoiceTranslationTags extends StatelessWidget {
  const _VoiceTranslationTags({required this.translation});

  final TranslationInfo translation;

  @override
  Widget build(BuildContext context) {
    final tags = <Widget>[
      if (translation.audioLanguage != MediaLanguage.unknown)
        _VoiceTag(
          label: 'аудио · ${translation.audioLanguage.label}',
          color: AppColors.textSoft,
        ),
      _VoiceTag(
        label:
            translation.kind == TranslationKind.subtitles &&
                translation.subtitleLanguage != MediaLanguage.unknown
            ? 'субтитры · ${translation.subtitleLanguage.label}'
            : translation.kind.label,
        color: AppColors.textMuted,
      ),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: tags,
    );
  }
}
