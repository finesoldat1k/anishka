import 'package:anishka/data/models/translation.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

class VoiceTag extends StatelessWidget {
  const VoiceTag({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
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

class VoiceTranslationTags extends StatelessWidget {
  const VoiceTranslationTags({super.key, required this.translation});

  final TranslationInfo translation;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (translation.audioLanguage != MediaLanguage.unknown)
        VoiceTag(
          label: 'аудио · ${translation.audioLanguage.label}',
          color: AppColors.textSoft,
        ),
      VoiceTag(
        label:
            translation.kind == TranslationKind.subtitles &&
                translation.subtitleLanguage != MediaLanguage.unknown
            ? 'субтитры · ${translation.subtitleLanguage.label}'
            : translation.kind.label,
        color: AppColors.textMuted,
      ),
    ],
  );
}
