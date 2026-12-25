import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:anishka/app/routing/app_router.dart';
import 'package:anishka/data/repositories/anime_repository.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/services/discord/discord_presence_service.dart';
import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/onboarding_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/navigation/page_navigation.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/theme/keyboard_scroll.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/app_background.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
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
    this.onboarding,
    this.discord,
  });

  final AppServices services;
  final LibraryStore library;
  final SearchStore search;
  final PlaybackSettingsStore playback;
  final AppSettingsStore settings;
  final OnboardingStore? onboarding;
  final DiscordPresenceService? discord;

  @override
  State<AnishkaApp> createState() => _AnishkaAppState();
}

class _AnishkaAppState extends State<AnishkaApp> {
  late final AppLifecycleListener _lifecycle;
  late final ModalRouteStack _modals = ModalRouteStack();
  final _discordObserver = DiscordRouteObserver();
  late final GoRouter _router = createAppRouter(
    observers: [_modals, _discordObserver],
    onboarding: widget.onboarding,
  );
  late final PageNavigation _navigation = PageNavigation(
    router: _router,
    modals: _modals,
  );

  @override
  void initState() {
    super.initState();
    widget.services.setSourceModuleTrustPrompt(_confirmSourceModule);
    widget.discord?.start();
    _lifecycle = AppLifecycleListener(
      onInactive: () => unawaited(_flushStorage()),
      onPause: () => unawaited(_flushStorage()),
      onExitRequested: () async {
        await _flushStorage();
        await widget.discord?.shutdown();
        return AppExitResponse.exit;
      },
    );
  }

  Future<void> _flushStorage() async {
    try {
      await Future.wait([
        if (widget.settings.config case final config?) config.flush(),
        widget.library.flush(),
      ]);
    } catch (_) {
      // The stores retain write errors for the settings screen.
    }
  }

  @override
  void dispose() {
    widget.services.setSourceModuleTrustPrompt(null);
    _lifecycle.dispose();
    _navigation.dispose();
    _router.dispose();
    _discordObserver.dispose();
    widget.discord?.dispose();
    super.dispose();
  }

  Future<bool> _confirmSourceModule(SourceModule module) async {
    final context = _router.routerDelegate.navigatorKey.currentContext;
    if (context == null || !mounted) return false;
    final hosts = module.hosts.map((host) => '• $host').join('\n');
    final trusted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('доверять внешнему источнику?'),
        content: SingleChildScrollView(
          child: Text(
            'источник «${module.displayName.toLowerCase()}» будет выполнять javascript-код '
            'версии ${module.version.toLowerCase()}.\n\n'
            'сеть разрешена только по https к этим хостам:\n$hosts\n\n'
            'код не получает доступ к файлам приложения или системным api. '
            'решение сохранится для этого скрипта и будет запрошено заново '
            'после его изменения.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('не доверять'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('доверять'),
          ),
        ],
      ),
    );
    return trusted == true;
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Page scopes subscribe to the observer directly; route changes must
        // not rebuild an ancestor provider while Navigator updates its stack.
        InheritedProvider<DiscordRouteObserver>.value(value: _discordObserver),
        if (widget.discord case final discord?)
          ChangeNotifierProvider<DiscordPresenceService>.value(value: discord),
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
                      child: HolidayDecorations(
                        enabled: widget.settings.holidayDecorations,
                        child: child ?? const SizedBox.shrink(),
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
  _AppTextScaler(this.system, this.factor)
    : textScaleFactor = system.scale(14) / 14 * factor;
  final TextScaler system;
  final double factor;

  @override
  double scale(double fontSize) => system.scale(fontSize) * factor;

  @override
  // MediaQuery compares this value before notifying text widgets. Keep the
  // previous value stable when the platform scaler starts returning a new size.
  final double textScaleFactor;
}
