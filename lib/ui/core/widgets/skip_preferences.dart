import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/utils/format.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class SkipPreferences extends StatelessWidget {
  const SkipPreferences({
    super.key,
    required this.seconds,
    required this.controller,
    required this.focusNode,
    required this.invalid,
    required this.onPreset,
    required this.onChanged,
    required this.onSubmitted,
  });

  final int seconds;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool invalid;
  final ValueChanged<int> onPreset;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    icon: AppIcons.clockClockwise,
    title: 'пропуск заставки',
    subtitle: 'на сколько кнопка » перематывает вперёд',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '+${formatDuration(Duration(seconds: seconds))}',
          style: preferenceValueStyle,
        ),
        const SizedBox(height: 4),
        Text('по умолчанию — 1:30', style: preferenceHintStyle),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in const [30, 60, 90, 120])
              PreferenceChip(
                label: formatDuration(Duration(seconds: preset)),
                selected: seconds == preset,
                onPressed: () => onPreset(preset),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 260,
            child: TextField(
              key: const ValueKey('skip-seconds-field'),
              controller: controller,
              focusNode: focusNode,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              decoration: InputDecoration(
                labelText: 'свой интервал',
                suffixText: 'сек',
                errorText: invalid ? 'введите от 1 до 600 секунд' : null,
                errorMaxLines: 2,
                helperText: 'от 1 до 600 секунд',
                helperMaxLines: 2,
                fillColor: AppColors.backgroundLift,
              ),
              onChanged: onChanged,
              onSubmitted: (_) => onSubmitted(),
              onTapOutside: (_) => focusNode.unfocus(),
            ),
          ),
        ),
      ],
    ),
  );
}
