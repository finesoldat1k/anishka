import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:material_ui/material_ui.dart';

/// Reveal the selected library in the desktop sidebar or the horizontal phone
/// rail, without moving the list of translations.
class VoiceFilterRail extends StatefulWidget {
  const VoiceFilterRail({
    super.key,
    required this.selectedIndex,
    required this.compact,
    required this.children,
  });

  final int selectedIndex;
  final bool compact;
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
    if (oldWidget.selectedIndex != widget.selectedIndex ||
        oldWidget.compact != widget.compact) {
      _revealSelection();
    }
  }

  void _revealSelection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.selectedIndex < 0) return;
      final item = _keys[widget.selectedIndex].currentContext;
      final target = item?.findRenderObject();
      if (item == null || target == null) return;
      final position = Scrollable.of(item).position;
      if (widget.compact) {
        position.ensureVisible(target, alignment: .5);
      } else {
        // Only move the sidebar when the selection is outside its viewport.
        position.ensureVisible(
          target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
        position.ensureVisible(
          target,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    while (_keys.length < widget.children.length) {
      _keys.add(GlobalKey());
    }
    final items = [
      for (final (index, item) in widget.children.indexed)
        KeyedSubtree(key: _keys[index], child: item),
    ];
    if (!widget.compact) {
      return Column(
        spacing: 5,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: items,
      );
    }
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      child: Row(spacing: 7, children: items),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
}
