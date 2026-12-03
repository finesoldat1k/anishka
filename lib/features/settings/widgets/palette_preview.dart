import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_palette.dart';
import '../../../ui/icons/app_icons.dart';
import '../../../ui/widgets/preference_card.dart';

class ThemePreview extends StatelessWidget {
  const ThemePreview({super.key, required this.palette, required this.name});
  final ThemePalette palette;
  final String name;

  @override
  Widget build(BuildContext context) {
    Color color(String token) => Color(palette[token]);
    return Container(
      key: const ValueKey('live-theme-preview'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color('background'),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color('border-strong')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'предпросмотр',
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 2,
              color: color('text-muted'),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            name.toLowerCase(),
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 22,
              height: 1.3,
              color: color('text'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'вечер для любимой истории',
            style: TextStyle(color: color('text-soft'), fontSize: 13),
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color('surface'),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color('border')),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 64,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [color('planned'), color('surface-high')],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: AppIcon(AppIcons.play, color: color('text')),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'новая серия',
                            style: TextStyle(
                              color: color('text'),
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '12 серий · приключения',
                            style: TextStyle(
                              color: color('text-muted'),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: .64,
                    color: color('planned'),
                    backgroundColor: color('surface-soft'),
                    minHeight: 4,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color('surface-high'),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'продолжить просмотр',
                    style: TextStyle(
                      color: color('text'),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in const [
                ('watching', 'смотрю'),
                ('planned', 'в планах'),
                ('favorite', 'избранное'),
                ('completed', 'просмотрено'),
              ])
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: color(item.$1).withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.$2,
                    style: TextStyle(color: color(item.$1), fontSize: 11),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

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
