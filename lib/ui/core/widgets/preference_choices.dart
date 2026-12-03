import 'package:anishka/ui/core/widgets/selection_card.dart';
import 'package:material_ui/material_ui.dart';

class PreferenceOption<T> {
  const PreferenceOption({
    required this.value,
    required this.title,
    this.subtitle,
    this.icon,
    this.key,
  });

  final T value;
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Key? key;
}

/// Equal-sized choices that wrap to a single column with larger text or less
/// space. Descriptions remain visible instead of being hidden in a dropdown.
class PreferenceChoices<T> extends StatelessWidget {
  const PreferenceChoices({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<PreferenceOption<T>> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final simple = options.every((option) => option.subtitle == null);
      final columns = simple
          ? (constraints.maxWidth / (138 * textScale)).floor().clamp(
              1,
              options.length.clamp(1, 5),
            )
          : constraints.maxWidth >= 540 * textScale
          ? 2
          : 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var start = 0; start < options.length; start += columns) ...[
            if (start > 0) const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var slot = 0; slot < columns; slot++) ...[
                    if (slot > 0) const SizedBox(width: 10),
                    if (start + slot < options.length)
                      Expanded(
                        child: SelectionCard(
                          key: options[start + slot].key,
                          title: options[start + slot].title,
                          subtitle: options[start + slot].subtitle,
                          icon: options[start + slot].icon,
                          selected: value == options[start + slot].value,
                          onTap: () => onChanged(options[start + slot].value),
                        ),
                      )
                    else
                      const Spacer(),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}
