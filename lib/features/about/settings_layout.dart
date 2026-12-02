import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../ui/icons/app_icons.dart';
import '../../ui/widgets/preference_card.dart';
import 'settings_sidebar.dart';

class SettingsLayout extends StatelessWidget {
  const SettingsLayout({
    super.key,
    required this.sections,
    required this.index,
    required this.tabs,
    required this.scroll,
    required this.child,
    this.onReset,
    this.resetLabel,
    this.resetEnabled = true,
  });

  final List<(IconData, String, String)> sections;
  final int index;
  final TabController tabs;
  final ScrollController scroll;
  final Widget child;
  final VoidCallback? onReset;
  final String? resetLabel;
  final bool resetEnabled;

  Future<void> _showSections(BuildContext context) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Container(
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
                    for (
                      var section = 0;
                      section < sections.length;
                      section++
                    ) ...[
                      if (settingsGroupLabel(section) case final group?)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
                          child: Text(group, style: preferenceHintStyle),
                        ),
                      Material(
                        color: Colors.transparent,
                        child: ListTile(
                          key: ValueKey(
                            'settings-menu-${sections[section].$2}',
                          ),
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
      ),
    );
    if (selected != null) tabs.animateTo(selected);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, viewport) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final wide = viewport.maxWidth >= 1060 * scale;
      final compactNavigation = viewport.maxWidth < 640 * scale;
      final short = viewport.maxHeight < 520;
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1360),
          child: Padding(
            padding: EdgeInsets.fromLTRB(wide ? 28 : 16, 0, wide ? 28 : 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Back navigation has its own row, so the title and navigation use
                // the same left edge at every window width.
                const SizedBox(height: 68),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        'настройки',
                        key: const ValueKey('settings-page-title'),
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontSize: short ? 23 : 28,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.8,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
                if (!short) ...[
                  const SizedBox(height: 8),
                  Text(
                    'оформление, просмотр и ваши данные',
                    style: preferenceHintStyle.copyWith(fontSize: 12.5),
                  ),
                ],
                SizedBox(height: short ? 16 : 24),
                if (!wide) ...[
                  Container(
                    key: const ValueKey('settings-navigation'),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        if (compactNavigation)
                          Expanded(
                            child: Tooltip(
                              message: 'все разделы настроек',
                              child: Semantics(
                                button: true,
                                label:
                                    'раздел ${sections[index].$2}, открыть список разделов',
                                child: Material(
                                  color: AppColors.planned.withValues(
                                    alpha: .1,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  child: InkWell(
                                    key: const ValueKey(
                                      'settings-section-selector',
                                    ),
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
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  sections[index].$2,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily: AppFonts.body,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color: AppColors.text,
                                                  ),
                                                ),
                                                Text(
                                                  'раздел ${index + 1} из ${sections.length}',
                                                  style: preferenceHintStyle
                                                      .copyWith(fontSize: 10.5),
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
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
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
                  ),
                  const SizedBox(height: 20),
                ],
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (wide) ...[
                        SettingsSidebar(
                          key: const ValueKey('settings-navigation'),
                          sections: sections,
                          value: index,
                          onSelected: tabs.animateTo,
                        ),
                        const SizedBox(width: 28),
                      ],
                      Expanded(
                        child: SingleChildScrollView(
                          controller: scroll,
                          key: const PageStorageKey('settings-content'),
                          padding: const EdgeInsets.only(bottom: 40),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _SectionHeader(
                                title: sections[index].$2,
                                description: sections[index].$3,
                                onReset: onReset,
                                resetLabel: resetLabel,
                                resetEnabled: resetEnabled,
                              ),
                              const SizedBox(height: 20),
                              child,
                            ],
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
    },
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.description,
    this.onReset,
    this.resetLabel,
    required this.resetEnabled,
  });
  final String title;
  final String description;
  final VoidCallback? onReset;
  final String? resetLabel;
  final bool resetEnabled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final titleWidget = Semantics(
        header: true,
        child: Text(
          title,
          style: TextStyle(
            fontFamily: AppFonts.display,
            color: AppColors.text,
            fontSize: 21,
            fontWeight: FontWeight.w500,
            letterSpacing: -.5,
          ),
        ),
      );
      final heading = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleWidget,
          const SizedBox(height: 7),
          Text(description, style: preferenceHintStyle.copyWith(fontSize: 12)),
        ],
      );
      final reset = onReset == null
          ? null
          : TextButton.icon(
              key: const ValueKey('settings-reset'),
              onPressed: !resetEnabled
                  ? null
                  : () {
                      FocusScope.of(context).unfocus();
                      onReset!();
                    },
              icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 15),
              label: Text(resetLabel!),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textMuted,
                textStyle: const TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 12,
                ),
              ),
            );
      if (constraints.maxWidth <
          620 * (MediaQuery.textScalerOf(context).scale(14) / 14)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: titleWidget),
                if (onReset != null) ...[
                  const SizedBox(width: 12),
                  IconButton(
                    key: const ValueKey('settings-reset'),
                    tooltip: resetLabel,
                    onPressed: !resetEnabled
                        ? null
                        : () {
                            FocusScope.of(context).unfocus();
                            onReset!();
                          },
                    icon: AppIcon(
                      AppIcons.arrowCounterClockwise,
                      size: 18,
                      color: resetEnabled
                          ? AppColors.textMuted
                          : AppColors.textFaint,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 7),
            Text(
              description,
              style: preferenceHintStyle.copyWith(fontSize: 12),
            ),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: heading),
          if (reset != null) ...[const SizedBox(width: 20), reset],
        ],
      );
    },
  );
}
