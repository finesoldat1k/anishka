import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/home/models/home_tab.dart';
import 'package:anishka/ui/home/widgets/home_tab_button.dart';
import 'package:material_ui/material_ui.dart';

/// Responsive tab bar: equal-width segments on desktop, scrollable pills on
/// mobile. The selected tab is kept in view automatically.
class HomeTabs extends StatefulWidget {
  const HomeTabs({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.counts,
  });

  final HomeTab selected;
  final ValueChanged<HomeTab> onSelected;
  final Map<HomeTab, int> counts;

  @override
  State<HomeTabs> createState() => _HomeTabsState();
}

class _HomeTabsState extends State<HomeTabs> {
  late final List<GlobalKey> _keys = List.generate(
    HomeTab.values.length,
    (index) => GlobalKey(),
  );

  @override
  void didUpdateWidget(covariant HomeTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final context = _keys[widget.selected.index].currentContext;
        if (context == null) return;
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final compact = constraints.maxWidth < 720 * textScale;
        final tabs = [
          for (final tab in HomeTab.values)
            HomeTabButton(
              key: _keys[tab.index],
              tab: tab,
              selected: tab == widget.selected,
              count: widget.counts[tab] ?? 0,
              compact: compact,
              onTap: () => widget.onSelected(tab),
            ),
        ];

        final content = compact
            ? AppWheelScroll(
                axis: Axis.horizontal,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      for (var i = 0; i < tabs.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        tabs[i],
                      ],
                    ],
                  ),
                ),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    for (var i = 0; i < tabs.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(child: tabs[i]),
                    ],
                  ],
                ),
              );

        return Container(
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.58),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: content,
        );
      },
    );
  }
}
