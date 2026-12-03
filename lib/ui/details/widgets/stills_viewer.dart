import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/details/widgets/stills_thumbnails.dart';
import 'package:anishka/ui/details/widgets/stills_viewer_controls.dart';
import 'package:anishka/utils/keyboard.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen stills viewer with swipe navigation and thumbnail rail.
class StillsViewer extends StatefulWidget {
  const StillsViewer({
    super.key,
    required this.stills,
    required this.initialIndex,
  });

  final List<String> stills;
  final int initialIndex;

  @override
  State<StillsViewer> createState() => _StillsViewerState();
}

class _StillsViewerState extends State<StillsViewer> {
  late PageController _pageController;
  late int _currentIndex;
  final _railController = AppWheelScrollController();
  final _focusNode = FocusNode(
    debugLabel: 'stills viewer',
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.stills.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.stills.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollRailToIndex(_currentIndex);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _railController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.stills.length) return;
    if (index == _currentIndex) return;
    setState(() => _currentIndex = index);
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(index);
      _scrollRailToIndex(index);
      return;
    }
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
    _scrollRailToIndex(index);
  }

  void _scrollRailToIndex(int index) {
    if (!_railController.hasClients) return;
    final compact = MediaQuery.sizeOf(context).width < 760;
    final itemWidth = StillsThumbnails.itemWidth(compact);
    final spacing = StillsThumbnails.itemSpacing(compact);
    final targetOffset =
        index * (itemWidth + spacing) -
        (_railController.position.viewportDimension - itemWidth) / 2;
    final offset = targetOffset.clamp(
      0.0,
      _railController.position.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      _railController.jumpTo(offset);
      return;
    }
    _railController.animateTo(
      offset,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || isEditingText || hasShortcutModifier) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.escape:
        if (event is KeyRepeatEvent) return KeyEventResult.handled;
        if (clearKeyboardNavigationFocus()) {
          _focusNode.requestFocus();
          return KeyEventResult.handled;
        }
        Navigator.of(context).maybePop();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
        _goTo(_currentIndex - 1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        _goTo(_currentIndex + 1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.home:
        _goTo(0);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.end:
        _goTo(widget.stills.length - 1);
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: FocusTraversalGroup(
        child: Material(
          color: Colors.black,
          child: Stack(
            children: [
              PageView.builder(
                controller: _pageController,
                scrollBehavior: ScrollConfiguration.of(context),
                physics: const BouncingScrollPhysics(),
                itemCount: widget.stills.length,
                onPageChanged: (index) {
                  setState(() => _currentIndex = index);
                  _scrollRailToIndex(index);
                },
                itemBuilder: (context, index) => Center(
                  child: AppImage(
                    url: widget.stills[index],
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              Positioned.fill(
                child: StillsViewerControls(
                  compact: compact,
                  currentIndex: _currentIndex,
                  count: widget.stills.length,
                  onClose: () => Navigator.of(context).pop(),
                  onPrevious: _currentIndex > 0
                      ? () => _goTo(_currentIndex - 1)
                      : null,
                  onNext: _currentIndex < widget.stills.length - 1
                      ? () => _goTo(_currentIndex + 1)
                      : null,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: StillsThumbnails(
                  stills: widget.stills,
                  currentIndex: _currentIndex,
                  compact: compact,
                  controller: _railController,
                  onSelected: _goTo,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
