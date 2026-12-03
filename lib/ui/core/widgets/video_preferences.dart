import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class VideoPreferences extends StatelessWidget {
  const VideoPreferences({
    super.key,
    required this.settings,
    this.onChanged,
    this.showQuality = true,
  });

  final PlaybackSettingsStore settings;
  final VoidCallback? onChanged;
  final bool showQuality;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (showQuality) ...[
        _QualityPreference(settings: settings),
        const SizedBox(height: 16),
      ],
      PreferenceCard(
        title: 'декодирование',
        subtitle: 'как устройство обрабатывает видео',
        icon: AppIcons.speedometer,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PreferenceChoices<VideoDecoderPreset>(
              value: settings.decoder,
              options: [
                for (final preset in VideoDecoderPreset.values)
                  PreferenceOption(
                    value: preset,
                    title: preset.label,
                    subtitle: preset.description,
                  ),
              ],
              onChanged: (value) {
                settings.setDecoder(value);
                onChanged?.call();
              },
            ),
            if (kIsWeb) ...[
              const SizedBox(height: 12),
              Text(
                'в браузере декодирование и буфер управляются автоматически.',
                style: preferenceHintStyle,
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      PreferenceCard(
        title: 'буфер',
        subtitle: 'запас видео для плавного просмотра',
        icon: AppIcons.broadcast,
        child: PreferenceChoices<VideoBufferPreset>(
          value: settings.buffer,
          options: [
            for (final preset in VideoBufferPreset.values)
              PreferenceOption(
                value: preset,
                title: preset.label,
                subtitle: preset.description,
              ),
          ],
          onChanged: (value) {
            settings.setBuffer(value);
            onChanged?.call();
          },
        ),
      ),
    ],
  );
}

class _QualityPreference extends StatelessWidget {
  const _QualityPreference({required this.settings});
  final PlaybackSettingsStore settings;
  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: 'предпочитаемое качество',
    subtitle: 'для следующих серий · с учётом доступного у источника',
    icon: AppIcons.highDefinition,
    child: PreferenceChoices<VideoQualityPreference>(
      value: settings.quality,
      options: [
        for (final preset in VideoQualityPreference.values)
          PreferenceOption(
            value: preset,
            title: preset.label,
            subtitle: preset.description,
          ),
      ],
      onChanged: settings.setQuality,
    ),
  );
}
