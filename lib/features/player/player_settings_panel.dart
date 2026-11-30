import 'package:material_ui/material_ui.dart';

import '../../core/storage/playback_settings_store.dart';
import '../../ui/icons/app_icons.dart';
import '../../ui/widgets/playback_preferences.dart';
import '../../ui/widgets/playback_settings_footer.dart';
import '../../ui/widgets/preference_card.dart';
import '../../ui/widgets/video_preferences.dart';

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
              PreferenceChip(
                label: 'звук и перемотка',
                icon: AppIcons.speakerHigh,
                selected: !_video,
                onPressed: () => setState(() => _video = false),
              ),
              PreferenceChip(
                label: 'декодер и буфер',
                icon: AppIcons.video,
                selected: _video,
                onPressed: () => setState(() => _video = true),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_video)
            VideoPreferences(
              settings: settings,
              onChanged: widget.onChanged,
              showQuality: false,
            )
          else
            PlaybackPreferences(settings: settings),
          const SizedBox(height: 16),
          PlaybackSettingsFooter(
            onReset: () {
              settings.reset();
              widget.onChanged();
            },
          ),
        ],
      );
    },
  );
}
