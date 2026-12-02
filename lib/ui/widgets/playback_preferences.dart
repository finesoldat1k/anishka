import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/storage/playback_settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../icons/app_icons.dart';
import 'preference_card.dart';
import 'language_preferences.dart';

/// The same persisted controls in application settings and the player's sheet.
class PlaybackPreferences extends StatefulWidget {
  const PlaybackPreferences({
    super.key,
    required this.settings,
    this.showLanguages = true,
  });
  final PlaybackSettingsStore settings;
  final bool showLanguages;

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
        PreferenceCard(
          icon: settings.volume == 0
              ? AppIcons.speakerSlash
              : AppIcons.speakerHigh,
          title: 'громкость',
          subtitle: 'комфортный уровень для всех серий',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${settings.volume.round()}%',
                key: const ValueKey('saved-volume-label'),
                style: preferenceValueStyle,
              ),
              Slider(
                key: const ValueKey('playback-volume-slider'),
                value: settings.volume,
                max: 100,
                divisions: 100,
                label: '${settings.volume.round()}%',
                semanticFormatterCallback: (value) => '${value.round()}%',
                onChanged: settings.setVolume,
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('0%', style: preferenceHintStyle),
                  Text('100%', style: preferenceHintStyle),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final volume in const [25, 50, 75, 100])
                    PreferenceChip(
                      label: '$volume%',
                      selected: settings.volume == volume,
                      onPressed: () => settings.setVolume(volume.toDouble()),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        PreferenceCard(
          icon: AppIcons.clockClockwise,
          title: 'пропуск заставки',
          subtitle: 'на сколько кнопка » перематывает вперёд',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '+${formatDuration(settings.skipDuration)}',
                style: preferenceValueStyle,
              ),
              const SizedBox(height: 4),
              const Text('по умолчанию — 1:30', style: preferenceHintStyle),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final seconds in const [30, 60, 90, 120])
                    PreferenceChip(
                      label: formatDuration(Duration(seconds: seconds)),
                      selected: settings.skipSeconds == seconds,
                      onPressed: () {
                        _focus.unfocus();
                        settings.setSkipSeconds(seconds);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                key: const ValueKey('skip-seconds-field'),
                controller: _seconds,
                focusNode: _focus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                decoration: InputDecoration(
                  labelText: 'свой интервал',
                  suffixText: 'сек',
                  errorText: invalidInterval
                      ? 'введите от 1 до 600 секунд'
                      : null,
                  errorMaxLines: 2,
                  helperText: 'от 1 до 600 секунд',
                  helperMaxLines: 2,
                  fillColor: AppColors.backgroundLift,
                ),
                onChanged: (text) {
                  final seconds = int.tryParse(text);
                  if (seconds != null && seconds >= 1 && seconds <= 600) {
                    settings.setSkipSeconds(seconds);
                  }
                  setState(() {});
                },
                onSubmitted: (_) {
                  _focus.unfocus();
                  _sync();
                },
                onTapOutside: (_) => _focus.unfocus(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        PreferenceCard(
          icon: AppIcons.skipForward,
          title: 'следующие серии',
          subtitle: 'кнопка с прогрессом до конца серии',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                decoration: BoxDecoration(
                  color: AppColors.backgroundLift,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('переключать автоматически'),
                          SizedBox(height: 3),
                          Text(
                            'запустить следующую серию в конце текущей',
                            style: preferenceHintStyle,
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      key: const ValueKey('auto-next-episode-switch'),
                      value: settings.autoNextEpisode,
                      activeTrackColor: AppColors.planned,
                      onChanged: settings.setAutoNextEpisode,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('показывать кнопку', style: preferenceHintStyle),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PreferenceChip(
                    label: 'в конце',
                    selected: settings.episodeActionLeadSeconds == 0,
                    onPressed: () => settings.setEpisodeActionLeadSeconds(0),
                  ),
                  PreferenceChip(
                    label: 'за 2 минуты',
                    selected: settings.episodeActionLeadSeconds == 120,
                    onPressed: () => settings.setEpisodeActionLeadSeconds(120),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'время показа также применяется к кнопке «вы досмотрели аниме».',
                style: preferenceHintStyle,
              ),
            ],
          ),
        ),
        if (widget.showLanguages) ...[
          const SizedBox(height: 12),
          LanguagePreferences(settings: settings),
        ],
      ],
    );
  }
}
