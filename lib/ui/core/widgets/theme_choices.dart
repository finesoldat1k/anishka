import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/theme_artwork.dart';
import 'package:material_ui/material_ui.dart';

/// The settings palette grid, also used during first-launch setup.
class ThemeChoices extends StatelessWidget {
  const ThemeChoices({
    super.key,
    required this.title,
    required this.themes,
    required this.selectedId,
    required this.onSelect,
  });
  final String title;
  final List<AppThemeDefinition> themes;
  final String selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSoft,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text('${themes.length}', style: preferenceHintStyle),
        ],
      ),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final columns = ((constraints.maxWidth + 12) / (154 * scale + 12))
              .floor()
              .clamp(1, 4);
          final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final theme in themes)
                SizedBox(
                  width: width,
                  child: _ThemeTile(
                    theme: theme,
                    selected: selectedId == theme.id,
                    onTap: () => onSelect(theme.id),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.theme,
    required this.selected,
    required this.onTap,
  });
  final AppThemeDefinition theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: 'тема ${theme.name}',
    child: Material(
      key: ValueKey('theme-choice-${theme.id}'),
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected
              ? AppColors.planned.withValues(alpha: .65)
              : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: AppInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(6),
              child: ThemeArtwork(palette: theme.palette),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 7, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    theme.name.toLowerCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 5),
                  SizedBox(
                    height:
                        32 * (MediaQuery.textScalerOf(context).scale(12) / 12),
                    child: Text(
                      theme.description.toLowerCase(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: preferenceHintStyle.copyWith(
                        fontSize: 10.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
