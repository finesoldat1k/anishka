import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/view_toggle.dart';
import 'package:anishka/ui/home/models/home_tab.dart';
import 'package:anishka/ui/home/widgets/home_tabs.dart';
import 'package:material_ui/material_ui.dart';

class HomeNavigation extends StatelessWidget {
  const HomeNavigation({
    super.key,
    required this.compact,
    required this.short,
    required this.selected,
    required this.onSelected,
    required this.counts,
    required this.mode,
    required this.onModeChanged,
  });

  final bool compact;
  final bool short;
  final HomeTab selected;
  final ValueChanged<HomeTab> onSelected;
  final Map<HomeTab, int> counts;
  final AnimeViewMode mode;
  final ValueChanged<AnimeViewMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final tabs = HomeTabs(
      selected: selected,
      onSelected: onSelected,
      counts: counts,
    );
    final viewToggle = ViewToggle(mode: mode, onChanged: onModeChanged);

    if (compact && !short) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tabs,
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'вид',
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 10.5,
                  color: AppColors.textFaint,
                ),
              ),
              const Spacer(),
              viewToggle,
            ],
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: tabs),
        const SizedBox(width: 10),
        viewToggle,
      ],
    );
  }
}
