import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:material_ui/material_ui.dart';

/// Preferred quality controls, independent of how the choice is saved.
class QualityPreferences extends StatelessWidget {
  const QualityPreferences({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final VideoQualityPreference value;
  final ValueChanged<VideoQualityPreference> onChanged;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: 'предпочитаемое качество',
    subtitle: 'для следующих серий · с учётом доступного у источника',
    icon: AppIcons.highDefinition,
    child: PreferenceChoices<VideoQualityPreference>(
      value: value,
      options: [
        for (final preset in VideoQualityPreference.values)
          PreferenceOption(
            key: ValueKey('preferred-quality-${preset.name}'),
            value: preset,
            title: preset.label,
            subtitle: preset.description,
          ),
      ],
      onChanged: onChanged,
    ),
  );
}
