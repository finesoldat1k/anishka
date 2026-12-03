import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/widgets/settings_sections.dart';
import 'package:material_ui/material_ui.dart';

class SettingsSectionMenu extends StatelessWidget {
  const SettingsSectionMenu({
    super.key,
    required this.sections,
    required this.index,
  });

  final List<(IconData, String, String)> sections;
  final int index;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .85,
    ),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
    ),
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.max,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'разделы настроек',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'закрыть',
                  onPressed: () => Navigator.pop(context),
                  icon: const AppIcon(AppIcons.x, size: 20),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              key: const ValueKey('settings-section-list'),
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
              children: [
                for (var section = 0; section < sections.length; section++) ...[
                  if (settingsGroupLabel(section) case final group?)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
                      child: Text(group, style: preferenceHintStyle),
                    ),
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      key: ValueKey('settings-menu-${sections[section].$2}'),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      selected: index == section,
                      selectedTileColor: AppColors.planned.withValues(
                        alpha: .1,
                      ),
                      selectedColor: AppColors.text,
                      leading: AppIcon(
                        sections[section].$1,
                        color: index == section
                            ? AppColors.planned
                            : AppColors.textMuted,
                      ),
                      title: Text(sections[section].$2),
                      subtitle: Text(
                        sections[section].$3,
                        style: preferenceHintStyle,
                      ),
                      trailing: index == section
                          ? AppIcon(
                              AppIcons.check,
                              color: AppColors.planned,
                              size: 18,
                            )
                          : null,
                      onTap: () => Navigator.pop(context, section),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
