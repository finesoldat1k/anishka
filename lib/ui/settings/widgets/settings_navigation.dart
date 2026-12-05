import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/widgets/settings_section_menu.dart';
import 'package:material_ui/material_ui.dart';

/// Section selector and scrollable tabs used below the wide sidebar layout.
class SettingsNavigation extends StatelessWidget {
  const SettingsNavigation({
    super.key,
    required this.sections,
    required this.index,
    required this.tabs,
    required this.compact,
  });

  final List<(IconData, String, String)> sections;
  final int index;
  final TabController tabs;
  final bool compact;

  Future<void> _showSections(BuildContext context) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          SettingsSectionMenu(sections: sections, index: index),
    );
    if (!context.mounted || selected == null) return;
    tabs.animateTo(selected);
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Container(
      key: const ValueKey('settings-navigation'),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          if (compact)
            Expanded(
              child: Tooltip(
                message: 'все разделы настроек',
                child: Semantics(
                  button: true,
                  label:
                      'раздел ${sections[index].$2}, открыть список разделов',
                  child: Material(
                    color: AppColors.planned.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      key: const ValueKey('settings-section-selector'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _showSections(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            AppIcon(
                              sections[index].$1,
                              size: 19,
                              color: AppColors.planned,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    sections[index].$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: AppFonts.body,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.text,
                                    ),
                                  ),
                                  Text(
                                    'раздел ${index + 1} из ${sections.length}',
                                    style: preferenceHintStyle.copyWith(
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            AppIcon(
                              AppIcons.caretDown,
                              size: 17,
                              color: AppColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          else ...[
            Expanded(
              child: TabBar(
                controller: tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: AppColors.planned.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(12),
                ),
                labelColor: AppColors.text,
                unselectedLabelColor: AppColors.textMuted,
                labelStyle: const TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                tabs: [
                  for (final section in sections)
                    Tab(
                      key: ValueKey('settings-tab-${section.$2}'),
                      height: 24 + 24 * scale,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppIcon(section.$1, size: 17),
                          const SizedBox(width: 8),
                          Text(section.$2),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Container(
              width: 1,
              height: 24,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: AppColors.borderStrong,
            ),
            IconButton(
              tooltip: 'все разделы настроек',
              onPressed: () => _showSections(context),
              icon: const AppIcon(AppIcons.list, size: 20),
            ),
          ],
        ],
      ),
    );
  }
}
