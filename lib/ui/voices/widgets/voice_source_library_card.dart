import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:material_ui/material_ui.dart';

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
