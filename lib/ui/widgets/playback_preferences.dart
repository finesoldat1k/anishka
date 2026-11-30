import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/storage/playback_settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../icons/app_icons.dart';

/// The same persisted controls in application settings and the player's sheet.
class PlaybackPreferences extends StatefulWidget {
  const PlaybackPreferences({super.key, required this.settings});
  final PlaybackSettingsStore settings;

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
        _PreferenceCard(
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
                style: _valueStyle,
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
                  Text('0%', style: _hintStyle),
                  Text('100%', style: _hintStyle),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final volume in const [25, 50, 75, 100])
                    _PresetChip(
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
        _PreferenceCard(
          icon: AppIcons.clockClockwise,
          title: 'пропуск заставки',
          subtitle: 'на сколько кнопка » перематывает вперёд',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '+${formatDuration(settings.skipDuration)}',
                style: _valueStyle,
              ),
              const SizedBox(height: 4),
              const Text('по умолчанию — 1:30', style: _hintStyle),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final seconds in const [30, 60, 90, 120])
                    _PresetChip(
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
        const Text('изменения сохраняются автоматически', style: _hintStyle),
      ],
    );
  }
}

const _hintStyle = TextStyle(
  fontFamily: AppFonts.body,
  fontSize: 11.5,
  height: 1.45,
  color: AppColors.textMuted,
);

const _valueStyle = TextStyle(
  fontFamily: AppFonts.display,
  fontSize: 28,
  height: 1.2,
  fontWeight: FontWeight.w500,
  color: AppColors.text,
  fontFeatures: [FontFeature.tabularFigures()],
);

class _PreferenceCard extends StatelessWidget {
  const _PreferenceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.planned.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: AppColors.planned),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(subtitle, style: _hintStyle),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        child,
      ],
    ),
  );
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onPressed(),
    showCheckmark: false,
    selectedColor: AppColors.planned.withValues(alpha: 0.16),
    backgroundColor: AppColors.backgroundLift,
    side: BorderSide(
      color: selected ? AppColors.planned : AppColors.borderStrong,
    ),
    labelStyle: TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: selected ? AppColors.text : AppColors.textSoft,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );
}
