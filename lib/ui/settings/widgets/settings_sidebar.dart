import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/core/widgets/preference_navigation_tile.dart';
import 'package:anishka/ui/settings/widgets/settings_sections.dart';
import 'package:flutter/services.dart' show appBuildName;
import 'package:material_ui/material_ui.dart';

class SettingsSidebar extends StatelessWidget {
  const SettingsSidebar({
    super.key,
    required this.sections,
    required this.value,
    required this.onSelected,
  });

  final List<(IconData, String, String)> sections;
  final int value;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 840;
    return SizedBox(
      width: 232,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < sections.length; index++)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (settingsGroupLabel(index) case final group?)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        14,
                        index == 0
                            ? 4
                            : compact
                            ? 14
                            : 22,
                        14,
                        compact ? 8 : 10,
                      ),
                      child: Text(
                        group,
                        style: preferenceHintStyle.copyWith(
                          fontSize: 10.5,
                          letterSpacing: .6,
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.only(bottom: compact ? 2 : 4),
                    child: PreferenceNavigationTile(
                      key: ValueKey('settings-tab-${sections[index].$2}'),
                      title: sections[index].$2,
                      verticalPadding: compact ? 10 : 13,
                      leading: AppIcon(sections[index].$1, size: 19),
                      selected: index == value,
                      onPressed: () => onSelected(index),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 16),
            Text(
              'анишка · ${appBuildName ?? '—'}',
              textAlign: TextAlign.center,
              style: preferenceHintStyle,
            ),
          ],
        ),
      ),
    );
  }
}
