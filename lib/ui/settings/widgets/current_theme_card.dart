import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/widgets/theme_artwork.dart';
import 'package:material_ui/material_ui.dart';

class CurrentThemeCard extends StatelessWidget {
  const CurrentThemeCard({
    super.key,
    required this.theme,
    required this.busy,
    required this.onReset,
    this.onClone,
    this.onEdit,
    this.onExport,
    this.onRemove,
  });

  final AppThemeDefinition theme;
  final bool busy;
  final VoidCallback onReset;
  final VoidCallback? onClone;
  final VoidCallback? onEdit;
  final VoidCallback? onExport;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.sizeOf(context).width <
        640 * (MediaQuery.textScalerOf(context).scale(14) / 14);
    final actions = Wrap(
      spacing: 2,
      runSpacing: 4,
      children: [
        _ThemeIconAction(
          tooltip: 'клонировать выбранную',
          icon: AppIcons.squaresFour,
          onPressed: busy ? null : onClone,
        ),
        _ThemeIconAction(
          tooltip: 'экспортировать выбранную',
          icon: AppIcons.arrowSquareOut,
          onPressed: busy ? null : onExport,
        ),
        _ThemeIconAction(
          tooltip: 'сбросить тему',
          icon: AppIcons.arrowCounterClockwise,
          onPressed: busy || theme.id == AppThemeDefinition.graphite.id
              ? null
              : onReset,
        ),
        if (!theme.builtIn)
          _ThemeIconAction(
            tooltip: 'удалить выбранную тему',
            icon: AppIcons.trash,
            color: AppColors.danger,
            onPressed: busy ? null : onRemove,
          ),
      ],
    );
    return PreferenceCard(
      title: 'текущая тема',
      subtitle: theme.builtIn ? 'встроенная палитра' : 'ваша палитра',
      icon: AppIcons.sparkle,
      trailing: compact ? null : actions,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact) ...[
            Align(alignment: Alignment.centerRight, child: actions),
            const SizedBox(height: 16),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              final details = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    theme.name.toLowerCase(),
                    style: TextStyle(
                      fontFamily: AppFonts.display,
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: AppColors.text,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    theme.description.toLowerCase(),
                    style: preferenceHintStyle,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final token in const [
                        'background',
                        'surface-high',
                        'text',
                        'planned',
                        'watching',
                        'favorite',
                      ])
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: Color(theme.palette[token]),
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.borderStrong),
                          ),
                        ),
                    ],
                  ),
                ],
              );
              if (constraints.maxWidth <
                  560 * (MediaQuery.textScalerOf(context).scale(14) / 14)) {
                return details;
              }
              return Row(
                children: [
                  SizedBox(
                    width: 184,
                    child: ThemeArtwork(palette: theme.palette),
                  ),
                  const SizedBox(width: 24),
                  Expanded(child: details),
                ],
              );
            },
          ),
          if (!theme.builtIn) ...[
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: busy ? null : onEdit,
                icon: const AppIcon(AppIcons.gear, size: 16),
                label: const Text('редактировать тему'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ThemeIconAction extends StatelessWidget {
  const _ThemeIconAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.color,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: AppIcon(
      icon,
      size: 18,
      color: onPressed == null
          ? AppColors.textMuted
          : color ?? AppColors.textSoft,
    ),
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
    padding: EdgeInsets.zero,
  );
}
