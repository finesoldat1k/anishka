import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

class ThemeColorPicker extends StatefulWidget {
  const ThemeColorPicker({super.key, required this.color, required this.name});
  final Color color;
  final String name;
  @override
  State<ThemeColorPicker> createState() => ThemeColorPickerState();
}

class ThemeColorPickerState extends State<ThemeColorPicker> {
  late HSVColor _color = HSVColor.fromColor(widget.color);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.name),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 72,
              decoration: BoxDecoration(
                color: _color.toColor(),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderStrong),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                ThemePalette.cssColor(_color.toColor().toARGB32())
                    .toLowerCase(),
              ),
            ),
            for (final item in [
              (
                'оттенок',
                _color.hue / 360,
                (double value) => _color.withHue(value * 360),
              ),
              (
                'насыщенность',
                _color.saturation,
                (double value) => _color.withSaturation(value),
              ),
              (
                'яркость',
                _color.value,
                (double value) => _color.withValue(value),
              ),
              (
                'непрозрачность',
                _color.alpha,
                (double value) => _color.withAlpha(value),
              ),
            ]) ...[
              const SizedBox(height: 8),
              Text(item.$1, style: preferenceHintStyle),
              Slider(
                value: item.$2,
                onChanged: (value) => setState(() => _color = item.$3(value)),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('отмена'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _color.toColor()),
        child: const Text('выбрать цвет'),
      ),
    ],
  );
}
