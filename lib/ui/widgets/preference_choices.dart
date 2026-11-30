import 'package:material_ui/material_ui.dart';

import 'selection_card.dart';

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
      final columns = constraints.maxWidth >= 540 * textScale ? 2 : 1;
      final width = (constraints.maxWidth - (columns - 1) * 10) / columns;

      double measure(String text, TextStyle style, double available) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: available.clamp(1, double.infinity));
        final height = painter.height;
        painter.dispose();
        return height;
      }

      var height = 60.0;
      for (final option in options) {
        // Include the selection card's border as well as its padding and
        // indicator; two pixels can move a whole word onto another line.
        final available = width - 67 - (option.icon == null ? 0 : 34);
        final required =
            32 +
            measure(option.title, SelectionCard.titleStyle, available) +
            (option.subtitle == null
                ? 0
                : 4 +
                      measure(
                        option.subtitle!,
                        SelectionCard.subtitleStyle,
                        available,
                      ));
        if (required > height) height = required;
      }

      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final option in options)
            SizedBox(
              width: width,
              height: height.ceilToDouble() + 2,
              child: SelectionCard(
                key: option.key,
                title: option.title,
                subtitle: option.subtitle,
                icon: option.icon,
                selected: value == option.value,
                onTap: () => onChanged(option.value),
              ),
            ),
        ],
      );
    },
  );
}
