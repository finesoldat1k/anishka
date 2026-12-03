import 'package:anishka/ui/core/navigation/page_history.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Side mouse buttons on desktop platforms; untouched on the web.
const _sideButtonPlatforms = {TargetPlatform.linux, TargetPlatform.windows};

/// Tracks routes pushed outside the router (dialogs, sheets, the stills
/// viewer): they live in the same navigator but never change the page stack.
class ModalRouteStack extends NavigatorObserver {
  final List<Route<dynamic>> _modals = [];
  final List<Route<dynamic>> _pages = [];

  bool get hasModal => _modals.isNotEmpty;

  /// The modal currently on top, if any.
  Route<dynamic>? get topModal => _modals.isEmpty ? null : _modals.last;

  /// The active routed page, excluding dialogs and other modal routes.
  Route<dynamic>? get topPage => _pages.isEmpty ? null : _pages.last;

  bool _isModal(Route<dynamic>? route) =>
      route != null &&
      route.settings is! Page &&
      (route is! PageRoute<dynamic> || !route.opaque);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isModal(route)) {
      _modals.add(route);
    } else {
      _pages.add(route);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _modals.remove(route);
    _pages.remove(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _modals.remove(route);
    _pages.remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _modals.remove(oldRoute);
    if (oldRoute != null) _pages.remove(oldRoute);
    if (newRoute != null) {
      if (_isModal(newRoute)) {
        _modals.add(newRoute);
      } else {
        _pages.add(newRoute);
      }
    }
  }
}

/// Page history driven by the router plus `Mouse4` / `Mouse5` handling.
///
/// The side buttons walk [history]; a top modal is closed first instead, and
/// the forward button never moves the page under a modal. Nothing here runs
/// on the web, where the browser owns those buttons.
class PageNavigation {
  PageNavigation({required this.router, required this.modals}) {
    router.routerDelegate.addListener(_recordCurrentPage);
  }

  final GoRouter router;
  final ModalRouteStack modals;
  final PageHistory history = PageHistory();

  /// Wrap the routed content so the side buttons reach [handlePointerDown].
  Widget attach(Widget child) =>
      Listener(onPointerDown: handlePointerDown, child: child);

  void dispose() => router.routerDelegate.removeListener(_recordCurrentPage);

  void handlePointerDown(PointerDownEvent event) {
    if (kIsWeb || !_sideButtonPlatforms.contains(defaultTargetPlatform)) {
      return;
    }
    if (event.buttons & kBackMouseButton != 0) {
      goBack();
    } else if (event.buttons & kForwardMouseButton != 0) {
      goForward();
    }
  }

  /// `Mouse4`: close the top modal if there is one, otherwise step back.
  void goBack() {
    if (modals.hasModal) {
      router.routerDelegate.navigatorKey.currentState?.maybePop();
      return;
    }
    if (!history.canGoBack) return;
    if (router.canPop()) {
      router.pop();
      return;
    }
    // The buffer still knows a page the stack lost (a `go` reset it).
    final target = history.back;
    if (target != null) router.go(target.location, extra: target.extra);
  }

  /// `Mouse5`: step forward, but never while a modal is on top.
  void goForward() {
    if (modals.hasModal) return;
    final target = history.forward;
    if (target == null) return;
    router.push(target.location, extra: target.extra);
  }

  void _recordCurrentPage() {
    final config = router.routerDelegate.currentConfiguration;
    if (config.matches.isEmpty) return;
    final last = config.matches.last;
    final entry = last is ImperativeRouteMatch
        ? PageHistoryEntry(last.matches.uri.toString(), last.matches.extra)
        : PageHistoryEntry(config.uri.toString(), config.extra);
    history.record(entry, stackDepth: config.matches.length);
  }
}
