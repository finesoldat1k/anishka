import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/settings/widgets/settings_navigation.dart';
import 'package:anishka/ui/settings/widgets/settings_section_header.dart';
import 'package:anishka/ui/settings/widgets/settings_sidebar.dart';
import 'package:material_ui/material_ui.dart';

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
                  SettingsNavigation(
                    sections: sections,
                    index: index,
                    tabs: tabs,
                    compact: compactNavigation,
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
                              SettingsSectionHeader(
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
