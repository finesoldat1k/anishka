import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/widgets/episode_preferences.dart';
import 'package:anishka/ui/core/widgets/language_preferences.dart';
import 'package:anishka/ui/core/widgets/skip_preferences.dart';
import 'package:anishka/ui/core/widgets/volume_preferences.dart';
import 'package:material_ui/material_ui.dart';

/// The same persisted controls in application settings and the player's sheet.
class PlaybackPreferences extends StatefulWidget {
  const PlaybackPreferences({
    super.key,
    required this.settings,
    this.showLanguages = true,
    this.showVolume = true,
    this.showPlayback = true,
  });
  final PlaybackSettingsStore settings;
  final bool showLanguages;
  final bool showVolume;
  final bool showPlayback;

  @override
  State<PlaybackPreferences> createState() => _PlaybackPreferencesState();
}

class _PlaybackPreferencesState extends State<PlaybackPreferences> {
  late final TextEditingController _seconds = TextEditingController(
    text: '${widget.settings.skipSeconds}',
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_sync);
    _focus.addListener(_sync);
  }

  @override
  void didUpdateWidget(PlaybackPreferences oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      oldWidget.settings.removeListener(_sync);
      widget.settings.addListener(_sync);
      _sync();
    }
  }

  void _sync() {
    if (!_focus.hasFocus) _seconds.text = '${widget.settings.skipSeconds}';
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.settings.removeListener(_sync);
    _focus.removeListener(_sync);
    _focus.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final entered = int.tryParse(_seconds.text);
    final invalidInterval =
        _focus.hasFocus && (entered == null || entered < 1 || entered > 600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showVolume)
          VolumePreferences(
            value: settings.volume,
            onChanged: settings.setVolume,
          ),
        if (widget.showVolume && widget.showPlayback)
          const SizedBox(height: 12),
        if (widget.showPlayback) ...[
          SkipPreferences(
            seconds: settings.skipSeconds,
            controller: _seconds,
            focusNode: _focus,
            invalid: invalidInterval,
            onPreset: (seconds) {
              _focus.unfocus();
              settings.setSkipSeconds(seconds);
            },
            onChanged: (text) {
              final seconds = int.tryParse(text);
              if (seconds != null && seconds >= 1 && seconds <= 600) {
                settings.setSkipSeconds(seconds);
              }
              setState(() {});
            },
            onSubmitted: () {
              _focus.unfocus();
              _sync();
            },
          ),
          const SizedBox(height: 12),
          EpisodePreferences(
            autoNext: settings.autoNextEpisode,
            leadSeconds: settings.episodeActionLeadSeconds,
            onAutoNextChanged: settings.setAutoNextEpisode,
            onLeadChanged: settings.setEpisodeActionLeadSeconds,
          ),
        ],
        if (widget.showLanguages) ...[
          const SizedBox(height: 12),
          LanguagePreferences(settings: settings),
        ],
      ],
    );
  }
}
