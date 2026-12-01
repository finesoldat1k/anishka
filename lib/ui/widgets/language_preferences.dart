import 'package:material_ui/material_ui.dart';

import '../../core/storage/playback_settings_store.dart';
import '../icons/app_icons.dart';
import 'preference_card.dart';
import 'preference_choices.dart';

class LanguagePreferences extends StatelessWidget {
  const LanguagePreferences({super.key, required this.settings});

  final PlaybackSettingsStore settings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferenceCard(
          icon: AppIcons.speakerHigh,
          title: 'язык аудио',
          subtitle: 'авто — язык выбранного перевода; предпочтение влияет на порядок',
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
        const SizedBox(height: 12),
        PreferenceCard(
          icon: AppIcons.subtitles,
          title: 'язык субтитров',
          subtitle: 'авто — язык выбранного перевода; выключено — без субтитров',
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
