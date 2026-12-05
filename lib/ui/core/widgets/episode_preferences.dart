import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

class EpisodePreferences extends StatelessWidget {
  const EpisodePreferences({
    super.key,
    required this.autoNext,
    required this.leadSeconds,
    required this.onAutoNextChanged,
    required this.onLeadChanged,
  });

  final bool autoNext;
  final int leadSeconds;
  final ValueChanged<bool> onAutoNextChanged;
  final ValueChanged<int> onLeadChanged;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    icon: AppIcons.skipForward,
    title: 'следующие серии',
    subtitle: 'кнопка с прогрессом до конца серии',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('переключать автоматически'),
                      const SizedBox(height: 3),
                      Text(
                        'запустить следующую серию в конце текущей',
                        style: preferenceHintStyle,
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  key: const ValueKey('auto-next-episode-switch'),
                  value: autoNext,
                  activeTrackColor: AppColors.planned,
                  onChanged: onAutoNextChanged,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('показывать кнопку', style: preferenceHintStyle),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PreferenceChip(
              label: 'в конце',
              selected: leadSeconds == 0,
              onPressed: () => onLeadChanged(0),
            ),
            PreferenceChip(
              label: 'за 2 минуты',
              selected: leadSeconds == 120,
              onPressed: () => onLeadChanged(120),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'время показа также применяется к кнопке «вы досмотрели аниме».',
          style: preferenceHintStyle,
        ),
      ],
    ),
  );
}
