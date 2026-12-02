import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../ui/icons/app_icons.dart';
import '../../ui/widgets/preference_card.dart';
import '../../ui/widgets/app_ink_well.dart';

String? settingsGroupLabel(int index) => switch (index) {
  0 => 'приложение',
  2 => 'просмотр',
  6 => 'система',
  _ => null,
};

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
  Widget build(BuildContext context) => SizedBox(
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
                      index == 0 ? 4 : 22,
                      14,
                      10,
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
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Semantics(
                    selected: index == value,
                    button: true,
                    child: Material(
                      color: index == value
                          ? AppColors.planned.withValues(alpha: .1)
                          : Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: index == value
                              ? AppColors.planned.withValues(alpha: .18)
                              : Colors.transparent,
                        ),
                      ),
                      child: AppInkWell(
                        key: ValueKey('settings-tab-${sections[index].$2}'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => onSelected(index),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                          child: Row(
                            children: [
                              AppIcon(
                                sections[index].$1,
                                size: 19,
                                color: index == value
                                    ? AppColors.planned
                                    : AppColors.textMuted,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  sections[index].$2,
                                  style: TextStyle(
                                    color: index == value
                                        ? AppColors.text
                                        : AppColors.textMuted,
                                    fontSize: 13,
                                    fontWeight: index == value
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (index == value) ...[
                                const SizedBox(width: 6),
                                AppIcon(
                                  AppIcons.caretRight,
                                  size: 14,
                                  color: AppColors.planned,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),
          Text(
            'анишка · 1.0.0',
            textAlign: TextAlign.center,
            style: preferenceHintStyle,
          ),
        ],
      ),
    ),
  );
}
