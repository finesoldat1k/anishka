import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_choices.dart';
import 'package:material_ui/material_ui.dart';

String playerQualityLabel(String quality) => switch (quality) {
  'auto' => 'авто',
  'embed' => 'embed',
  _ => '${quality}p',
};

class PlayerQualityPanel extends StatelessWidget {
  const PlayerQualityPanel({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: 'разрешение',
    icon: AppIcons.highDefinition,
    child: PreferenceChoices<String>(
      value: value,
      options: [
        for (final quality in options)
          PreferenceOption(
            value: quality,
            title: playerQualityLabel(quality),
            subtitle: switch (quality) {
              'auto' => 'лучшее доступное качество',
              '1080' => 'максимальная чёткость',
              '720' => 'баланс чёткости и трафика',
              '480' => 'меньше трафика',
              _ => null,
            },
          ),
      ],
      onChanged: onChanged,
    ),
  );
}
