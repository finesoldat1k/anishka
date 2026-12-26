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
          AudioLanguagePreferences(
            value: settings.audioLanguage,
            onChanged: settings.setAudioLanguage,
          ),
        if (showAudio && showSubtitles) const SizedBox(height: 12),
        if (showSubtitles)
          SubtitleLanguagePreferences(
            value: settings.subtitles,
            onChanged: settings.setSubtitles,
          ),
      ],
    ),
  );
}

/// Shared audio choices; the caller owns persistence or a setup draft.
class AudioLanguagePreferences extends StatelessWidget {
  const AudioLanguagePreferences({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final AudioLanguagePreference value;
  final ValueChanged<AudioLanguagePreference> onChanged;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    icon: AppIcons.speakerHigh,
    title: 'язык аудиодорожки',
    subtitle: 'какую дорожку выбрать в плеере, если у видео их несколько',
    child: PreferenceChoices<AudioLanguagePreference>(
      value: value,
      options: [
        for (final option in AudioLanguagePreference.values)
          PreferenceOption(
            key: ValueKey('preferred-audio-${option.name}'),
            value: option,
            title: option.label,
          ),
      ],
      onChanged: onChanged,
    ),
  );
}

/// Shared subtitle choices, including automatic selection and disabling them.
class SubtitleLanguagePreferences extends StatelessWidget {
  const SubtitleLanguagePreferences({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final SubtitlePreference value;
  final ValueChanged<SubtitlePreference> onChanged;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    icon: AppIcons.subtitles,
    title: 'язык субтитров',
    subtitle: 'авто — язык выбранного перевода; можно отключить полностью',
    child: PreferenceChoices<SubtitlePreference>(
      value: value,
      options: [
        for (final option in SubtitlePreference.values)
          PreferenceOption(
            key: ValueKey('preferred-subtitles-${option.name}'),
            value: option,
            title: option.label,
          ),
      ],
      onChanged: onChanged,
    ),
  );
}
