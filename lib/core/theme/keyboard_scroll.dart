import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../router/page_navigation.dart';

final Set<LogicalKeyboardKey> _pageKeys = {
  LogicalKeyboardKey.pageUp,
  LogicalKeyboardKey.pageDown,
  LogicalKeyboardKey.arrowUp,
  LogicalKeyboardKey.arrowDown,
  LogicalKeyboardKey.home,
  LogicalKeyboardKey.end,
};

/// Keyboard scrolling for the whole app.
///
/// The widget sits above [MaterialApp], so text fields, lists with focus, the
/// player and menus see these keys first and keep their own handling. Only
/// presses nobody claimed reach this level: then the keys scroll the list
/// that has focus, or — when focus is not inside a scrollable — the vertical
/// scrollable of the current screen. With a modal open only that modal is
/// searched, so the page behind a dialog stays put.
class KeyboardScroll extends StatefulWidget {
  const KeyboardScroll({super.key, this.modals, required this.child});

  /// Open dialogs, sheets and viewers; they scope the screen search.
  final ModalRouteStack? modals;
  final Widget child;

  /// Preserve the platform defaults while routing plain up/down arrows to the
  /// currently focused scrollable. Editable widgets and player controls have
  /// more local shortcuts and keep precedence over these bindings.
  static Map<ShortcutActivator, Intent> get shortcuts => {
    ...WidgetsApp.defaultShortcuts,
    const SingleActivator(LogicalKeyboardKey.arrowUp): ScrollIntent(
      direction: AxisDirection.up,
    ),
    const SingleActivator(LogicalKeyboardKey.arrowDown): ScrollIntent(
      direction: AxisDirection.down,
    ),
  };

  static Map<Type, Action<Intent>> get actions => {
    ...WidgetsApp.defaultActions,
    ScrollIntent: _KeyboardScrollAction(),
  };

  @override
  State<KeyboardScroll> createState() => _KeyboardScrollState();
}

class _KeyboardScrollState extends State<KeyboardScroll> {
  final FocusNode _node = FocusNode(debugLabel: 'KeyboardScroll');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_hasModifier) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (!_pageKeys.contains(key)) return KeyEventResult.ignored;

    final target = _target(node);
    if (target == null) return KeyEventResult.ignored;
    final position = target.position;
    if (!position.hasPixels) return KeyEventResult.ignored;

    switch (key) {
      case LogicalKeyboardKey.pageUp:
        _nudge(position, -0.8 * position.viewportDimension);
      case LogicalKeyboardKey.pageDown:
        _nudge(position, 0.8 * position.viewportDimension);
      case LogicalKeyboardKey.arrowUp:
        _nudge(position, -50);
      case LogicalKeyboardKey.arrowDown:
        _nudge(position, 50);
      case LogicalKeyboardKey.home:
        position.jumpTo(position.minScrollExtent);
      case LogicalKeyboardKey.end:
        position.jumpTo(position.maxScrollExtent);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _nudge(ScrollPosition position, double delta) {
    final target = position.pixels + delta;
    position.jumpTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  ScrollableState? _target(FocusNode node) {
    final primary = FocusManager.instance.primaryFocus?.context;
    final scope = _modalContext() ?? _pageContext();
    if (scope != null) {
      if (primary != null && _isDescendantOf(primary, scope)) {
        final focused = Scrollable.maybeOf(primary, axis: Axis.vertical);
        if (_canScroll(focused)) return focused;
      }
      return _screenScrollable(scope);
    }
    if (primary != null) {
      final focused = Scrollable.maybeOf(primary, axis: Axis.vertical);
      if (_canScroll(focused)) return focused;
    }
    final root = node.context;
    return root == null ? null : _screenScrollable(root);
  }

  void _scroll(ScrollIntent intent) {
    if (axisDirectionToAxis(intent.direction) != Axis.vertical) {
      ScrollAction().invoke(
        intent,
        FocusManager.instance.primaryFocus?.context,
      );
      return;
    }
    final target = _target(_node);
    if (target == null) return;
    final distance = intent.type == ScrollIncrementType.page
        ? 0.8 * target.position.viewportDimension
        : 50.0;
    _nudge(
      target.position,
      intent.direction == AxisDirection.up ? -distance : distance,
    );
  }

  BuildContext? _modalContext() {
    final modal = widget.modals?.topModal;
    return modal is ModalRoute ? modal.subtreeContext : null;
  }

  BuildContext? _pageContext() {
    final page = widget.modals?.topPage;
    return page is ModalRoute ? page.subtreeContext : null;
  }

  bool get _hasModifier {
    final keyboard = HardwareKeyboard.instance;
    return keyboard.isShiftPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed;
  }

  bool _canScroll(ScrollableState? scrollable) =>
      scrollable != null &&
      scrollable.position.hasPixels &&
      scrollable.position.maxScrollExtent > scrollable.position.minScrollExtent;

  bool _isDescendantOf(BuildContext context, BuildContext ancestor) {
    if (identical(context, ancestor)) return true;
    if (context is! Element || ancestor is! Element) return false;
    var found = false;
    context.visitAncestorElements((element) {
      if (identical(element, ancestor)) {
        found = true;
        return false;
      }
      return true;
    });
    return found;
  }

  /// The largest visible vertical scrollable that can move; on equal sizes
  /// the outer one wins because it is visited first.
  ScrollableState? _screenScrollable(BuildContext root) {
    if (root is! Element || !root.mounted) return null;
    final view = View.maybeOf(root);
    if (view == null) return null;
    final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);

    ScrollableState? best;
    double bestArea = -1;

    void visit(Element element) {
      final widget = element.widget;
      if (widget is Scrollable) {
        final state = (element as StatefulElement).state as ScrollableState;
        final position = state.position;
        if (position.hasPixels &&
            axisDirectionToAxis(state.axisDirection) == Axis.vertical &&
            position.maxScrollExtent > position.minScrollExtent) {
          final renderObject = element.renderObject;
          if (renderObject is RenderBox && renderObject.attached) {
            final topLeft = renderObject.localToGlobal(Offset.zero);
            final bounds = topLeft & renderObject.size;
            final visible = bounds.intersect(screen);
            if (!visible.isEmpty) {
              final area = visible.width * visible.height;
              if (area > bestArea) {
                best = state;
                bestArea = area;
              }
            }
          }
        }
      }
      element.visitChildren(visit);
    }

    visit(root);
    return best;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _node,
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _onKey,
    child: widget.child,
  );
}

class _KeyboardScrollAction extends ContextAction<ScrollIntent> {
  _KeyboardScrollState? _state(BuildContext? context) =>
      context?.findAncestorStateOfType<_KeyboardScrollState>();

  @override
  bool isEnabled(ScrollIntent intent, [BuildContext? context]) {
    final keyboard = HardwareKeyboard.instance;
    return !keyboard.isShiftPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed &&
        _state(context) != null;
  }

  @override
  void invoke(ScrollIntent intent, [BuildContext? context]) {
    _state(context)?._scroll(intent);
  }
}
