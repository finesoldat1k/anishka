import 'package:material_ui/material_ui.dart';

import '../../core/storage/app_settings_store.dart';
import '../../core/storage/theme_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_palette.dart';
import '../../ui/icons/app_icons.dart';
import '../../ui/widgets/app_ink_well.dart';
import '../../ui/widgets/preference_card.dart';
import 'settings_disclosure.dart';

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
    final theme = settings.selectedTheme;
    final custom = settings.themes.where((theme) => !theme.builtIn).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferenceCard(
          title: 'текущая тема',
          subtitle: theme.builtIn ? 'встроенная палитра' : 'ваша палитра',
          icon: AppIcons.sparkle,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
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
              PopupMenuButton<String>(
                tooltip: 'действия с темой',
                enabled: !busy,
                onSelected: (action) {
                  switch (action) {
                    case 'reset':
                      settings.selectTheme(AppThemeDefinition.graphite.id);
                    case 'remove':
                      onRemove?.call();
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'reset',
                    enabled: theme.id != AppThemeDefinition.graphite.id,
                    child: const Text('сбросить тему'),
                  ),
                  if (!theme.builtIn)
                    PopupMenuItem(
                      value: 'remove',
                      child: Text(
                        'удалить выбранную тему',
                        style: TextStyle(color: AppColors.danger),
                      ),
                    ),
                ],
                icon: AppIcon(
                  AppIcons.dotsThree,
                  size: 20,
                  color: AppColors.textSoft,
                ),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: EdgeInsets.zero,
                splashRadius: 20,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                                border: Border.all(
                                  color: AppColors.borderStrong,
                                ),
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
                        child: _ThemeArtwork(palette: theme.palette),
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
        _ThemeGroup(
          title: 'встроенные палитры',
          themes: AppThemeDefinition.builtIns,
          selectedId: settings.themeId,
          onSelect: settings.selectTheme,
        ),
        const SizedBox(height: 26),
        if (custom.isNotEmpty)
          _ThemeGroup(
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
          _ThemeFilesDisclosure(repository: repository),
        ],
      ],
    );
  }
}

class _ThemeIconAction extends StatelessWidget {
  const _ThemeIconAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: AppIcon(icon, size: 18, color: AppColors.textSoft),
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
    padding: EdgeInsets.zero,
  );
}

class _ThemeFilesDisclosure extends StatelessWidget {
  const _ThemeFilesDisclosure({required this.repository});
  final ThemeRepository repository;

  @override
  Widget build(BuildContext context) {
    final hasWarnings = repository.warnings.isNotEmpty;
    return SettingsDisclosure(
      key: const ValueKey('theme-files'),
      title: 'файлы тем',
      subtitle: hasWarnings
          ? 'не удалось загрузить файлов: ${repository.warnings.length}'
          : 'папка с css-палитрами и обновление списка',
      icon: AppIcons.images,
      warning: hasWarnings,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsFilePath(label: 'папка тем', path: repository.directory),
          const SizedBox(height: 12),
          Text(
            repository.files.isVirtual
                ? 'css-файлы хранятся в браузере. используйте импорт и экспорт для переноса на другое устройство.'
                : 'добавляйте и редактируйте css-файлы в этой папке. изменения появляются в приложении во время работы.',
            style: preferenceHintStyle,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: repository.reload,
              icon: const AppIcon(AppIcons.arrowClockwise, size: 16),
              label: const Text('обновить список'),
            ),
          ),
          if (hasWarnings) ...[
            const SizedBox(height: 8),
            Text(
              repository.warnings.join('\n').toLowerCase(),
              style: preferenceHintStyle.copyWith(color: AppColors.danger),
            ),
          ],
        ],
      ),
    );
  }
}

class _ThemeGroup extends StatelessWidget {
  const _ThemeGroup({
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
              child: _ThemeArtwork(palette: theme.palette),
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

class _ThemeArtwork extends StatelessWidget {
  const _ThemeArtwork({required this.palette});
  final ThemePalette palette;

  @override
  Widget build(BuildContext context) {
    Color color(String token) => Color(palette[token]);
    return AspectRatio(
      aspectRatio: 2,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color('background'),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            Container(
              width: 22,
              decoration: BoxDecoration(
                color: color('surface'),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      width: 10,
                      height: 3,
                      decoration: BoxDecoration(
                        color: i == 0 ? color('planned') : color('text-faint'),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 24,
                        height: 4,
                        decoration: BoxDecoration(
                          color: color('text'),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 10,
                        height: 4,
                        decoration: BoxDecoration(
                          color: color('planned'),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Row(
                      children: [
                        for (var i = 0; i < 3; i++) ...[
                          if (i > 0) const SizedBox(width: 5),
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    i == 0
                                        ? color('planned').withValues(alpha: .6)
                                        : color('surface-soft'),
                                    color('surface'),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
