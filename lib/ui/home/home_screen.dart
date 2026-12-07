import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:anishka/ui/core/widgets/holiday_overlay.dart';
import 'package:anishka/ui/home/models/home_tab.dart';
import 'package:anishka/ui/home/view_models/home_view_model.dart';
import 'package:anishka/ui/home/widgets/home_content.dart';
import 'package:anishka/ui/home/widgets/home_header.dart';
import 'package:anishka/ui/home/widgets/home_navigation.dart';
import 'package:anishka/utils/layout.dart';
import 'package:flutter/gestures.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeViewModel _model;
  final GlobalKey _contentViewportKey = GlobalKey();
  ScrollPosition? _homeScrollPosition;

  @override
  void initState() {
    super.initState();
    _model = HomeViewModel(
      library: context.read<LibraryStore>(),
      settings: context.read<AppSettingsStore>(),
    );
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  void _selectTab(HomeTab tab) {
    if (tab == _model.tab) return;
    _homeScrollPosition = null;
    _model.selectTab(tab);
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
      scrollFromPointer(position, delta, kind: event.kind);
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) => _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final mode = _model.mode;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    final short = MediaQuery.sizeOf(context).height < 500;
    final padding = pagePadding(width);

    final content = HomeContent(
      tab: _model.tab,
      entries: _model.entries,
      grid: mode == AnimeViewMode.grid,
      onOpen: _openAnime,
      onBrowse: () => _selectTab(HomeTab.airing),
    );

    return DiscordActivityScope(
      activity: _model.tab == HomeTab.airing
          ? DiscordActivity.catalog()
          : DiscordActivity.library(_model.tab.label),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: HolidayOverlay(
          child: RightEdgeScrollbarScope(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerSignal: _forwardWheelFromGaps,
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: kMaxContentWidth,
                    ),
                    child: Column(
                      children: [
                        HomeHeader(
                          compact: compact,
                          onSearchTap: () => context.push('/search'),
                          onAboutTap: () => context.push('/settings'),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: padding),
                          child: HomeNavigation(
                            compact: compact,
                            short: short,
                            selected: _model.tab,
                            onSelected: _selectTab,
                            counts: _model.counts,
                            mode: mode,
                            onModeChanged: _model.setMode,
                          ),
                        ),
                        SizedBox(height: short ? 8 : 16),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: padding),
                            child:
                                NotificationListener<ScrollMetricsNotification>(
                                  onNotification: _rememberScrollMetrics,
                                  child:
                                      NotificationListener<ScrollNotification>(
                                        key: _contentViewportKey,
                                        onNotification: _rememberScrollPosition,
                                        child: AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 230,
                                          ),
                                          switchInCurve: Curves.easeOutCubic,
                                          switchOutCurve: Curves.easeInCubic,
                                          transitionBuilder:
                                              (child, animation) {
                                                return FadeTransition(
                                                  opacity: animation,
                                                  child: SlideTransition(
                                                    position: Tween<Offset>(
                                                      begin: const Offset(
                                                        0,
                                                        0.015,
                                                      ),
                                                      end: Offset.zero,
                                                    ).animate(animation),
                                                    child: child,
                                                  ),
                                                );
                                              },
                                          child: SizedBox.expand(
                                            child: content,
                                          ),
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
          ),
        ),
      ),
    );
  }
}
