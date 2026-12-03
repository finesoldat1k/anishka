import 'package:anishka/data/models/translation.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:anishka/ui/player/view_models/playback_tracks_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

class PlayerTracksPanel extends StatelessWidget {
  const PlayerTracksPanel({super.key, required this.controller});
  final PlaybackTracksController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final audio = controller.audioTracks;
      final subtitles = controller.subtitleTracks;
      final translation = controller.translation;
      final audioOptions = [AudioTrack.auto(), ...audio];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PreferenceCard(
            icon: AppIcons.speakerHigh,
            title: 'аудиодорожка',
            subtitle: 'звук текущей серии',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PreferenceChoices<String>(
                  value: controller.selectedAudio.id,
                  options: [
                    for (final (index, track) in audioOptions.indexed)
                      PreferenceOption(
                        value: track.id,
                        title: track.id == 'auto'
                            ? 'авто'
                            : _trackTitle(
                                track.title,
                                track.language,
                                'дорожка $index',
                              ),
                        subtitle: track.id == 'auto'
                            ? 'выбор источника · ${translation.audioLanguage.label}'
                            : _trackDescription(track.title, 'дорожка $index'),
                      ),
                  ],
                  onChanged: (id) => controller.selectAudio(
                    audioOptions.firstWhere((track) => track.id == id),
                  ),
                ),
                if (audio.isEmpty) ...[
                  const SizedBox(height: 12),
                  _TrackHint(
                    icon: AppIcons.info,
                    message: 'других аудиодорожек у этой серии нет',
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          PreferenceCard(
            icon: AppIcons.subtitles,
            title: 'субтитры',
            subtitle: 'текст поверх видео',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (subtitles.isNotEmpty)
                  PreferenceChoices<String>(
                    value: controller.selectedSubtitle.id,
                    options: [
                      const PreferenceOption(
                        value: 'no',
                        title: 'выключены',
                        subtitle: 'без текста поверх видео',
                        key: ValueKey('subtitles-off'),
                      ),
                      for (final (index, track) in subtitles.indexed)
                        PreferenceOption(
                          value: track.id,
                          title: _trackTitle(
                            track.title,
                            track.language,
                            'дорожка ${index + 1}',
                          ),
                          subtitle: _trackDescription(
                            track.title,
                            'дорожка ${index + 1}',
                          ),
                        ),
                    ],
                    onChanged: (id) => controller.selectSubtitle(
                      id == 'no'
                          ? SubtitleTrack.no()
                          : subtitles.firstWhere((track) => track.id == id),
                    ),
                  ),
                if (subtitles.isEmpty) ...[
                  _TrackHint(
                    icon: AppIcons.subtitles,
                    message: translation.kind == TranslationKind.subtitles
                        ? 'отдельной дорожки нет. вшитые в видео '
                              'субтитры нельзя отключить.'
                        : 'источник не добавил субтитры к этой серии',
                  ),
                ],
              ],
            ),
          ),
          if (controller.error != null) ...[
            const SizedBox(height: 12),
            _TrackHint(
              icon: AppIcons.warningCircle,
              message: controller.error!,
              tone: AppColors.danger,
            ),
          ],
        ],
      );
    },
  );

  static String _trackTitle(String? title, String? language, String fallback) {
    final parsed = MediaLanguage.parse(language);
    return parsed == MediaLanguage.unknown
        ? mediaTrackLabel(title?.toLowerCase(), null, fallback)
        : parsed.label;
  }

  static String _trackDescription(String? title, String fallback) {
    final name = title?.trim().toLowerCase() ?? '';
    return name.isEmpty ||
            const {
              'ru',
              'rus',
              'russian',
              'русский',
              'en',
              'eng',
              'english',
              'английский',
              'ja',
              'jp',
              'jpn',
              'japanese',
              'японский',
            }.contains(name)
        ? fallback
        : name;
  }
}

class _TrackHint extends StatelessWidget {
  const _TrackHint({required this.icon, required this.message, this.tone});

  final IconData icon;
  final String message;
  final Color? tone;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.backgroundLift,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(icon, size: 18, color: tone ?? AppColors.textMuted),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: preferenceHintStyle)),
      ],
    ),
  );
}
