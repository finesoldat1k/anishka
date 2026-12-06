import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:anishka/app/routing/app_router.dart';
import 'package:anishka/data/repositories/anime_repository.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/navigation/page_navigation.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/theme/keyboard_scroll.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/app_background.dart';
import 'package:anishka/ui/core/widgets/holiday_overlay.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class AnishkaApp extends StatefulWidget {
  const AnishkaApp({
    super.key,
    required this.services,
    required this.library,
    required this.search,
    required this.playback,
    required this.settings,
  });

  final AppServices services;
  final LibraryStore library;
  final SearchStore search;
  final PlaybackSettingsStore playback;
  final AppSettingsStore settings;

  @override
  State<AnishkaApp> createState() => _AnishkaAppState();
}

class _AnishkaAppState extends State<AnishkaApp> {
  late final AppLifecycleListener _lifecycle;
  final _playerVisible = ValueNotifier(false);
  bool _routeUpdateScheduled = false;
  late final ModalRouteStack _modals = ModalRouteStack();
  late final GoRouter _router = createAppRouter(observers: [_modals]);
  late final PageNavigation _navigation = PageNavigation(
    router: _router,
    modals: _modals,
  );

  @override
  void initState() {
    super.initState();
    _router.routerDelegate.addListener(_updatePlayerVisibility);
    _lifecycle = AppLifecycleListener(
      onInactive: () => unawaited(_flushSettings()),
      onPause: () => unawaited(_flushSettings()),
      onExitRequested: () async {
        await _flushSettings();
        return AppExitResponse.exit;
      },
    );
  }

  void _updatePlayerVisibility() {
    if (_routeUpdateScheduled) return;
    _routeUpdateScheduled = true;
    // The router also notifies while mounting its initial route. Update the
    // overlay after layout so that notification never rebuilds an ancestor.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _routeUpdateScheduled = false;
      if (!mounted) return;
      final config = _router.routerDelegate.currentConfiguration;
      final last = config.matches.lastOrNull;
      final path = last is ImperativeRouteMatch
          ? last.matches.uri.path
          : config.uri.path;
      _playerVisible.value = path.startsWith('/watch/');
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _flushSettings() async {
    try {
      await widget.settings.config?.flush();
    } catch (_) {
      // The config store retains the error for the settings screen.
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _router.routerDelegate.removeListener(_updatePlayerVisibility);
    _playerVisible.dispose();
    _navigation.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppServices>.value(value: widget.services),
        Provider<AnimeRepository>.value(value: widget.services.repository),
        ChangeNotifierProvider<LibraryStore>.value(value: widget.library),
        ChangeNotifierProvider<SearchStore>.value(value: widget.search),
        ChangeNotifierProvider<PlaybackSettingsStore>.value(
          value: widget.playback,
        ),
        ChangeNotifierProvider<AppSettingsStore>.value(value: widget.settings),
      ],
      child: ListenableBuilder(
        listenable: widget.settings,
        builder: (context, _) => KeyboardScroll(
          modals: _modals,
          child: MaterialApp.router(
            title: 'анишка',
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(
              palette: widget.settings.themePalette,
              iconScale: widget.settings.iconSize.scale,
              cardScale: widget.settings.animeCardSize.scale,
              densityScale: widget.settings.density.scale,
              visualDensity: widget.settings.density.visualDensity,
            ),
            darkTheme: buildAppTheme(
              palette: widget.settings.themePalette,
              iconScale: widget.settings.iconSize.scale,
              cardScale: widget.settings.animeCardSize.scale,
              densityScale: widget.settings.density.scale,
              visualDensity: widget.settings.density.visualDensity,
            ),
            themeMode: ThemeMode.dark,
            scrollBehavior: const AppScrollBehavior(),
            shortcuts: KeyboardScroll.shortcuts,
            actions: KeyboardScroll.actions,
            routerConfig: _router,
            builder: (context, child) {
              final media = MediaQuery.of(context);
              return _navigation.attach(
                MediaQuery(
                  data: media.copyWith(
                    textScaler: _AppTextScaler(
                      media.textScaler,
                      widget.settings.textSize.scale,
                    ),
                  ),
                  child: AppKeyboardScope(
                    navigatorKey: _router.routerDelegate.navigatorKey,
                    child: AppBackground(
                      child: ListenableBuilder(
                        listenable: _playerVisible,
                        child: child ?? const SizedBox.shrink(),
                        builder: (context, child) {
                          return HolidayOverlay(
                            enabled:
                                widget.settings.holidayDecorations &&
                                !_playerVisible.value,
                            child: child!,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Compose the app preference with the operating system's accessibility scale.
class _AppTextScaler extends TextScaler {
  const _AppTextScaler(this.system, this.factor);
  final TextScaler system;
  final double factor;

  @override
  double scale(double fontSize) => system.scale(fontSize) * factor;

  @override
  double get textScaleFactor => system.scale(14) / 14 * factor;
}
