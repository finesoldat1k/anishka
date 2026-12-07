import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/discord/discord_presence_service.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

/// Observe routed pages only: opening a dialog keeps the current activity.
class DiscordRouteObserver extends NavigatorObserver with ChangeNotifier {
  final _pages = <Route<dynamic>>[];

  bool isTopPage(Route<dynamic> route) =>
      _pages.isNotEmpty && identical(_pages.last, route);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PageRoute<dynamic>) return;
    _pages.add(route);
    notifyListeners();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_pages.remove(route)) notifyListeners();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_pages.remove(route)) notifyListeners();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _pages.indexOf(oldRoute);
    if (index < 0) return;
    if (newRoute is PageRoute<dynamic>) {
      _pages[index] = newRoute;
    } else {
      _pages.removeAt(index);
    }
    notifyListeners();
  }
}

/// Each page retains its last activity while covered by another routed page.
/// Returning restores it without refetching metadata or publishing hidden pages.
class DiscordPresencePage extends StatefulWidget {
  const DiscordPresencePage({
    super.key,
    required this.activity,
    required this.child,
  });

  final DiscordActivity activity;
  final Widget child;

  @override
  State<DiscordPresencePage> createState() => _DiscordPresencePageState();
}

class _DiscordPresencePageState extends State<DiscordPresencePage> {
  late DiscordActivity _activity = widget.activity;
  DiscordPresenceService? _presence;
  DiscordRouteObserver? _observer;
  PageRoute<dynamic>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _presence = context.read<DiscordPresenceService?>();
    final observer = context.read<DiscordRouteObserver?>();
    final route = ModalRoute.of(context);
    if (!identical(_observer, observer) || !identical(_route, route)) {
      _observer?.removeListener(_publishLater);
      _observer = observer;
      _route = route is PageRoute<dynamic> ? route : null;
      _observer?.addListener(_publishLater);
    }
    _publishLater();
  }

  @override
  void didUpdateWidget(covariant DiscordPresencePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activity == oldWidget.activity) _activity = widget.activity;
    _publishLater();
  }

  void _setActivity(DiscordActivity? value) {
    final next = value ?? widget.activity;
    if (_activity == next) return;
    _activity = next;
    _publishLater();
  }

  void _publishLater() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _route == null) return;
      final active = _observer?.isTopPage(_route!) ?? _route!.isCurrent;
      if (active) _presence?.setActivity(_activity);
    });
  }

  @override
  void dispose() {
    _observer?.removeListener(_publishLater);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _DiscordPageContext(page: this, child: widget.child);
}

class _DiscordPageContext extends InheritedWidget {
  const _DiscordPageContext({required this.page, required super.child});
  final _DiscordPresencePageState page;

  @override
  bool updateShouldNotify(_DiscordPageContext oldWidget) =>
      page != oldWidget.page;
}

/// Enrich the containing page with data already loaded by its screen model.
class DiscordActivityScope extends StatefulWidget {
  const DiscordActivityScope({
    super.key,
    required this.activity,
    required this.child,
  });
  final DiscordActivity? activity;
  final Widget child;

  @override
  State<DiscordActivityScope> createState() => _DiscordActivityScopeState();
}

class _DiscordActivityScopeState extends State<DiscordActivityScope> {
  _DiscordPresencePageState? _page;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _page = context
        .dependOnInheritedWidgetOfExactType<_DiscordPageContext>()
        ?.page;
    _updatePage();
  }

  @override
  void didUpdateWidget(covariant DiscordActivityScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activity != widget.activity) _updatePage();
  }

  void _updatePage() => _page?._setActivity(widget.activity);

  @override
  Widget build(BuildContext context) => widget.child;
}
