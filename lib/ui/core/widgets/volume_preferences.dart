import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

class VolumePreferences extends StatelessWidget {
  const VolumePreferences({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    icon: value == 0 ? AppIcons.speakerSlash : AppIcons.speakerHigh,
    title: 'громкость',
    subtitle: 'комфортный уровень для всех серий',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            '${value.round()}%',
            key: const ValueKey('saved-volume-label'),
            style: preferenceValueStyle.copyWith(fontSize: 25),
          ),
        ),
        Slider(
          key: const ValueKey('playback-volume-slider'),
          value: value,
          max: 100,
          divisions: 100,
          label: '${value.round()}%',
          semanticFormatterCallback: (value) => '${value.round()}%',
          onChanged: onChanged,
        ),
        Row(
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
            for (final volume in const [0, 25, 50, 75, 100])
              PreferenceChip(
                label: '$volume%',
                selected: value == volume,
                onPressed: () => onChanged(volume.toDouble()),
              ),
          ],
        ),
      ],
    ),
  );
}
