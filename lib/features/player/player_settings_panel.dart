import 'package:material_ui/material_ui.dart';

import '../../core/storage/playback_settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../ui/widgets/playback_preferences.dart';
import '../../ui/widgets/selection_card.dart';

class PlayerSettingsPanel extends StatefulWidget {
  const PlayerSettingsPanel({
    super.key,
    required this.settings,
    required this.onChanged,
  });
  final PlaybackSettingsStore settings;
  final VoidCallback onChanged;

  @override
  State<PlayerSettingsPanel> createState() => _PlayerSettingsPanelState();
}

class _PlayerSettingsPanelState extends State<PlayerSettingsPanel> {
  bool _video = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final settings = widget.settings;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('звук и перемотка'),
                selected: !_video,
                onSelected: (_) => setState(() => _video = false),
                showCheckmark: false,
              ),
              ChoiceChip(
                label: const Text('декодер и буфер'),
                selected: _video,
                onSelected: (_) => setState(() => _video = true),
                showCheckmark: false,
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (!_video)
            PlaybackPreferences(settings: settings)
          else ...[
            const Text(
              'декодирование',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 10),
            for (final preset in VideoDecoderPreset.values) ...[
              SelectionCard(
                title: preset.label,
                subtitle: preset.description,
                selected: settings.decoder == preset,
                onTap: () {
                  settings.setDecoder(preset);
                  widget.onChanged();
                },
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 12),
            const Text(
              'буфер',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 10),
            for (final preset in VideoBufferPreset.values) ...[
              SelectionCard(
                title: preset.label,
                subtitle: preset.description,
                selected: settings.buffer == preset,
                onTap: () {
                  settings.setBuffer(preset);
                  widget.onChanged();
                },
              ),
              const SizedBox(height: 8),
            ],
          ],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                settings.reset();
                widget.onChanged();
              },
              child: const Text('сбросить настройки плеера'),
            ),
          ),
        ],
      );
    },
  );
}
