import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the selected filter visible after a reset, resize or provider reorder
/// without scrolling the vertical catalog that contains the rail.
class VoiceFilterRail extends StatefulWidget {
  const VoiceFilterRail({
    super.key,
    required this.selectedIndex,
    required this.spacing,
    required this.children,
  });

  final int selectedIndex;
  final double spacing;
  final List<Widget> children;

  @override
  State<VoiceFilterRail> createState() => _VoiceFilterRailState();
}

class _VoiceFilterRailState extends State<VoiceFilterRail> {
  final _scroll = AppWheelScrollController(keepScrollOffset: false);
  final _keys = <GlobalKey>[];

  @override
  void initState() {
    super.initState();
    _revealSelection();
  }

  @override
  void didUpdateWidget(VoiceFilterRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) _revealSelection();
  }

  void _revealSelection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || widget.selectedIndex < 0) return;
      final target = _keys[widget.selectedIndex].currentContext
          ?.findRenderObject();
      if (target != null) _scroll.position.ensureVisible(target, alignment: .5);
    });
  }

  @override
  Widget build(BuildContext context) {
    while (_keys.length < widget.children.length) {
      _keys.add(GlobalKey());
    }
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: widget.spacing,
        children: [
          for (final (index, item) in widget.children.indexed)
            KeyedSubtree(key: _keys[index], child: item),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
}
