import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:anishka/ui/voices/models/voice_catalog_data.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

class VoiceOptionTile extends StatelessWidget {
  const VoiceOptionTile({
    super.key,
    required this.choice,
    required this.onOpen,
  });
  final VoiceChoice choice;
  final ValueChanged<AnimeSource> onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final compact = constraints.maxWidth < 520 * scale;
      final source = choice.source;
      final voice = source.voiceover;
      final current = choice.lastEpisode != null;
      final count = episodesLabel(source.episodes.length);
      final theme = Theme.of(context).textTheme;
      final translation = voice.translation;
      final subtitles = translation.kind == TranslationKind.subtitles;
      final language = subtitles
          ? translation.subtitleLanguage
          : translation.audioLanguage;
      final label = [
        translation.kind.label,
        if (language != MediaLanguage.unknown) language.label,
      ].join(' · ');
      final episodes = Text(
        count,
        style: theme.labelLarge?.copyWith(
          color: AppColors.textSoft,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
      final radius = BorderRadius.circular(15);
      return Material(
        borderRadius: radius,
        color: current
            ? AppColors.planned.withValues(alpha: .1)
            : Colors.transparent,
        child: AppInkWell(
          label:
              'выбрать ${choice.title}, $label, $count${current ? ', смотрели серию ${choice.lastEpisode}' : ''}',
          borderRadius: radius,
          onTap: () => onOpen(source),
          child: ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 5 : 12,
                vertical: compact ? 12 : 14,
              ),
              child: Row(
                children: [
                  VoiceAvatar(
                    title: choice.title,
                    logoUrl: voice.logoUrl,
                    source: source.sourceType,
                    size: compact ? 40 : 46,
                    radius: 13,
                  ),
                  SizedBox(width: compact ? 12 : 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          choice.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.titleSmall?.copyWith(
                            fontSize: compact ? 13 : 14.5,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 14,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              label,
                              style: theme.bodySmall?.copyWith(
                                height: 1.3,
                                color: subtitles
                                    ? AppColors.textSoft
                                    : AppColors.textMuted,
                              ),
                            ),
                            if (compact) episodes,
                            if (choice.lastEpisode case final episode?)
                              Text(
                                'смотрели серию $episode',
                                style: theme.labelMedium?.copyWith(
                                  color: Color.lerp(
                                    AppColors.planned,
                                    AppColors.text,
                                    .5,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    AppIcon(
                      AppIcons.filmStrip,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(width: 7),
                    episodes,
                  ],
                  SizedBox(width: compact ? 8 : 24),
                  AppIcon(
                    AppIcons.caretRight,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
