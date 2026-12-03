import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:material_ui/material_ui.dart';

class LanguagePreferences extends StatelessWidget {
  const LanguagePreferences({
    super.key,
    required this.settings,
    this.showAudio = true,
    this.showSubtitles = true,
  });

  final PlaybackSettingsStore settings;
  final bool showAudio;
  final bool showSubtitles;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showAudio)
          PreferenceCard(
            icon: AppIcons.speakerHigh,
            title: 'язык аудио',
            subtitle: 'предпочтительная озвучка будет предложена первой',
            child: PreferenceChoices<AudioLanguagePreference>(
              value: settings.audioLanguage,
              options: [
                for (final option in AudioLanguagePreference.values)
                  PreferenceOption(
                    key: ValueKey('preferred-audio-${option.name}'),
                    value: option,
                    title: option.label,
                  ),
              ],
              onChanged: settings.setAudioLanguage,
            ),
          ),
        if (showAudio && showSubtitles) const SizedBox(height: 12),
        if (showSubtitles)
          PreferenceCard(
            icon: AppIcons.subtitles,
            title: 'язык субтитров',
            subtitle:
                'авто — язык выбранного перевода; можно отключить полностью',
            child: PreferenceChoices<SubtitlePreference>(
              value: settings.subtitles,
              options: [
                for (final option in SubtitlePreference.values)
                  PreferenceOption(
                    key: ValueKey('preferred-subtitles-${option.name}'),
                    value: option,
                    title: option.label,
                  ),
              ],
              onChanged: settings.setSubtitles,
            ),
          ),
      ],
    ),
  );
}
