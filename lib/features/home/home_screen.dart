import 'package:flutter/gestures.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models/anime_release.dart';
import '../../core/models/shikimori_anime.dart';
import '../../core/storage/library_store.dart';
import '../../core/storage/app_settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/layout.dart';
import '../../ui/widgets/view_toggle.dart';
import 'home_tab.dart';
import 'widgets/home_header.dart';
import 'widgets/home_tabs.dart';
import 'widgets/library_view.dart';
import 'widgets/ongoing_view.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeTab _tab = HomeTab.airing;
  final GlobalKey _contentViewportKey = GlobalKey();
  ScrollPosition? _homeScrollPosition;

  void _selectTab(HomeTab tab) {
    if (tab == _tab) return;
    _homeScrollPosition = null;
    setState(() => _tab = tab);
  }

  bool _rememberScrollPosition(ScrollNotification notification) {
    final scrollable = notification.context
        ?.findAncestorStateOfType<ScrollableState>();
    final position = scrollable?.position;
    if (position != null &&
        axisDirectionToAxis(notification.metrics.axisDirection) ==
            Axis.vertical) {
      _homeScrollPosition = position;
    }
    return false;
  }

  bool _rememberScrollMetrics(ScrollMetricsNotification notification) {
    final scrollable = notification.context
        .findAncestorStateOfType<ScrollableState>();
    final position = scrollable?.position;
    if (position != null &&
        axisDirectionToAxis(notification.metrics.axisDirection) ==
            Axis.vertical) {
      _homeScrollPosition = position;
    }
    return false;
  }

  void _forwardWheelFromGaps(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        (event.kind != PointerDeviceKind.mouse &&
            event.kind != PointerDeviceKind.trackpad)) {
      return;
    }

    final viewport = _contentViewportKey.currentContext?.findRenderObject();
    if (viewport is RenderBox && viewport.hasSize) {
      final local = viewport.globalToLocal(event.position);
      if ((Offset.zero & viewport.size).contains(local)) return;
      if (local.dy < 0 || local.dy > viewport.size.height) return;
    }

    final position = _homeScrollPosition;
    if (position == null || !position.hasContentDimensions) return;
    final delta = event.scrollDelta.dy != 0
        ? event.scrollDelta.dy
        : event.scrollDelta.dx;
    if (delta == 0) return;

    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!position.hasContentDimensions) return;
      position.pointerScroll(delta);
      event.respond(allowPlatformDefault: false);
    });
  }

  void _openAnime(Object anime) {
    if (anime is AnimeRelease) {
      final id = anime.shikimoriId;
      if (id != null && id > 0) {
        context.push('/anime/shikimori/$id');
      }
    } else if (anime is ShikimoriAnime) {
      context.push('/anime/shikimori/${anime.id}', extra: anime);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryStore>();
    final settings = context.watch<AppSettingsStore>();
    final mode = settings.viewMode;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    final short = MediaQuery.sizeOf(context).height < 500;
    final padding = pagePadding(width);

    final counts = <HomeTab, int>{
      HomeTab.favorites: library.countFavorites(),
      HomeTab.watching: library.countStatus(CollectionStatus.watching),
      HomeTab.planned: library.countStatus(CollectionStatus.planned),
      HomeTab.completed: library.countStatus(CollectionStatus.completed),
    };

    final content = switch (_tab) {
      HomeTab.airing => OngoingView(
        key: const ValueKey('airing'),
        onOpen: _openAnime,
        grid: mode == AnimeViewMode.grid,
      ),
      HomeTab.favorites => LibraryView(
        key: const ValueKey('favorites'),
        tab: HomeTab.favorites,
        entries: library.favorites(),
        onOpen: _openAnime,
        onBrowse: () => _selectTab(HomeTab.airing),
        grid: mode == AnimeViewMode.grid,
      ),
      HomeTab.watching => LibraryView(
        key: const ValueKey('watching'),
        tab: HomeTab.watching,
        entries: library.byStatus(CollectionStatus.watching),
        onOpen: _openAnime,
        onBrowse: () => _selectTab(HomeTab.airing),
        grid: mode == AnimeViewMode.grid,
      ),
      HomeTab.planned => LibraryView(
        key: const ValueKey('planned'),
        tab: HomeTab.planned,
        entries: library.byStatus(CollectionStatus.planned),
        onOpen: _openAnime,
        onBrowse: () => _selectTab(HomeTab.airing),
        grid: mode == AnimeViewMode.grid,
      ),
      HomeTab.completed => LibraryView(
        key: const ValueKey('completed'),
        tab: HomeTab.completed,
        entries: library.byStatus(CollectionStatus.completed),
        onOpen: _openAnime,
        onBrowse: () => _selectTab(HomeTab.airing),
        grid: mode == AnimeViewMode.grid,
      ),
    };

    final viewToggle = ViewToggle(mode: mode, onChanged: settings.setViewMode);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerSignal: _forwardWheelFromGaps,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding,
                      short ? 8 : 16,
                      padding,
                      10,
                    ),
                    child: HomeHeader(
                      compact: compact,
                      onSearchTap: () => context.push('/search'),
                      onAboutTap: () => context.push('/settings'),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: padding),
                    child: compact && !short
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              HomeTabs(
                                selected: _tab,
                                onSelected: _selectTab,
                                counts: counts,
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Text(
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
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: HomeTabs(
                                  selected: _tab,
                                  onSelected: _selectTab,
                                  counts: counts,
                                ),
                              ),
                              const SizedBox(width: 10),
                              viewToggle,
                            ],
                          ),
                  ),
                  SizedBox(height: short ? 8 : 16),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: padding),
                      child: NotificationListener<ScrollMetricsNotification>(
                        onNotification: _rememberScrollMetrics,
                        child: NotificationListener<ScrollNotification>(
                          key: _contentViewportKey,
                          onNotification: _rememberScrollPosition,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 230),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, animation) {
                              return FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.015),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              );
                            },
                            child: SizedBox.expand(child: content),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
