import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

class ThemeColorField extends StatelessWidget {
  const ThemeColorField({
    super.key,
    required this.token,
    required this.label,
    required this.color,
    required this.baseColor,
    required this.controller,
    required this.enabled,
    required this.invalid,
    required this.changed,
    required this.onChanged,
    required this.onPick,
    required this.onReset,
  });

  final String token;
  final String label;
  final int color;
  final int baseColor;
  final TextEditingController controller;
  final bool enabled;
  final bool invalid;
  final bool changed;
  final ValueChanged<String> onChanged;
  final VoidCallback onPick;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final input = Row(
      children: [
        Tooltip(
          message: 'выбрать цвет: $label',
          child: InkWell(
            onTap: enabled ? onPick : null,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 44,
              height: 48,
              decoration: BoxDecoration(
                color: Color(color),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderStrong),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            key: ValueKey('theme-color-$token'),
            controller: controller,
            enabled: enabled,
            style: const TextStyle(
              fontSize: 13,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              labelText: 'hex',
              isDense: true,
              errorText: invalid ? 'неверный цвет' : null,
              errorMaxLines: 2,
            ),
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 36,
          child: changed
              ? IconButton(
                  tooltip: 'вернуть исходный цвет',
                  onPressed: enabled ? onReset : null,
                  icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 15),
                )
              : null,
        ),
      ],
    );
    final fieldLabel = Tooltip(
      message: '--$token',
      child: Text(
        label,
        style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.textSoft),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth <
              500 * (MediaQuery.textScalerOf(context).scale(14) / 14)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [fieldLabel, const SizedBox(height: 10), input],
            );
          }
          return Row(
            children: [
              Expanded(child: fieldLabel),
              const SizedBox(width: 16),
              SizedBox(width: 232, child: input),
            ],
          );
        },
      ),
    );
  }
}
