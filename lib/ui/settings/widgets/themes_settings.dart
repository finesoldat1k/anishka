import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/widgets/current_theme_card.dart';
import 'package:anishka/ui/settings/widgets/theme_choices.dart';
import 'package:anishka/ui/settings/widgets/theme_files.dart';
import 'package:material_ui/material_ui.dart';

class ThemesSettings extends StatelessWidget {
  const ThemesSettings({
    super.key,
    required this.settings,
    required this.busy,
    this.onCreate,
    this.onClone,
    this.onEdit,
    this.onImport,
    this.onExport,
    this.onRemove,
  });
  final AppSettingsStore settings;
  final bool busy;
  final VoidCallback? onCreate;
  final VoidCallback? onClone;
  final VoidCallback? onEdit;
  final VoidCallback? onImport;
  final VoidCallback? onExport;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final custom = settings.themes.where((theme) => !theme.builtIn).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CurrentThemeCard(
          theme: settings.selectedTheme,
          busy: busy,
          onReset: () => settings.selectTheme(AppThemeDefinition.graphite.id),
          onClone: onClone,
          onEdit: onEdit,
          onExport: onExport,
          onRemove: onRemove,
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: busy ? null : onCreate,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.text,
                foregroundColor: AppColors.background,
              ),
              icon: const AppIcon(AppIcons.sparkle, size: 16),
              label: const Text('создать тему'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : onImport,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const AppIcon(AppIcons.arrowSquareOut, size: 16),
              label: const Text('импортировать css'),
            ),
          ],
        ),
        const SizedBox(height: 26),
        ThemeChoices(
          title: 'встроенные палитры',
          themes: AppThemeDefinition.builtIns,
          selectedId: settings.themeId,
          onSelect: settings.selectTheme,
        ),
        const SizedBox(height: 26),
        if (custom.isNotEmpty)
          ThemeChoices(
            title: 'ваши темы',
            themes: custom,
            selectedId: settings.themeId,
            onSelect: settings.selectTheme,
          )
        else
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(AppIcons.images, size: 22, color: AppColors.textMuted),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'место для ваших тем',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.textSoft,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'создайте палитру в редакторе, клонируйте понравившуюся или загрузите css.',
                        style: preferenceHintStyle,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (settings.themeRepository case final repository?) ...[
          const SizedBox(height: 20),
          ThemeFiles(repository: repository),
        ],
      ],
    );
  }
}
