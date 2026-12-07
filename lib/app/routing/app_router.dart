import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/storage/onboarding_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/navigation/app_transition_page.dart';
import 'package:anishka/ui/core/navigation/related_route_args.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:anishka/ui/core/widgets/gradient_button.dart';
import 'package:anishka/ui/core/widgets/holiday_overlay.dart';
import 'package:anishka/ui/details/details_screen.dart';
import 'package:anishka/ui/episodes/episodes_screen.dart';
import 'package:anishka/ui/home/home_screen.dart';
import 'package:anishka/ui/home/ongoing_screen.dart';
import 'package:anishka/ui/onboarding/onboarding_screen.dart';
import 'package:anishka/ui/player/player_screen.dart';
import 'package:anishka/ui/related/related_screen.dart';
import 'package:anishka/ui/search/search_screen.dart';
import 'package:anishka/ui/settings/settings_screen.dart';
import 'package:anishka/ui/voices/voiceover_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

GoRouter createAppRouter({
  List<NavigatorObserver> observers = const [],
  OnboardingStore? onboarding,
}) {
  return GoRouter(
    initialLocation: '/',
    observers: observers,
    refreshListenable: onboarding,
    redirect: (context, state) {
      if (onboarding?.completed != false || state.uri.path == '/welcome') {
        return null;
      }
      return Uri(
        path: '/welcome',
        queryParameters: {'next': state.uri.toString()},
      ).toString();
    },
    routes: [
      GoRoute(
        path: '/welcome',
        name: 'welcome',
        pageBuilder: (context, state) => _page(
          context,
          state,
          AppTransitionKind.settings,
          OnboardingScreen(
            onboarding: onboarding,
            canExit: onboarding?.completed ?? true,
            nextLocation: _setupDestination(state.uri.queryParameters['next']),
          ),
        ),
      ),
      GoRoute(
        path: '/',
        name: 'home',
        pageBuilder: (context, state) =>
            _page(context, state, AppTransitionKind.fade, const HomeScreen()),
      ),
      GoRoute(
        path: '/ongoing',
        name: 'ongoing',
        pageBuilder: (context, state) => _page(
          context,
          state,
          AppTransitionKind.collection,
          const OngoingScreen(),
        ),
      ),
      GoRoute(
        path: '/search',
        name: 'search',
        pageBuilder: (context, state) => _page(
          context,
          state,
          AppTransitionKind.search,
          const SearchScreen(),
        ),
      ),
      GoRoute(
        path: '/about',
        name: 'about',
        redirect: (context, state) => '/settings',
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        pageBuilder: (context, state) => _page(
          context,
          state,
          AppTransitionKind.settings,
          const SettingsScreen(),
        ),
      ),
      GoRoute(
        path: '/anime/shikimori/:id',
        name: 'anime-shikimori',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null || id <= 0) {
            return const _RouteError().asPage(context, state);
          }
          final extra = state.extra;
          final preview = extra is ShikimoriAnime ? extra : null;
          return _page(
            context,
            state,
            AppTransitionKind.details,
            DetailsScreen(shikimoriId: id, preview: preview),
          );
        },
        // A player return uses go(), so these parents must remain in the
        // declarative stack even when there is no previous route to pop to.
        routes: [
          GoRoute(
            path: 'voices',
            name: 'anime-voices',
            pageBuilder: (context, state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '');
              if (id == null || id <= 0) {
                return const _RouteError().asPage(context, state);
              }
              // A return to episodes may carry only the playing source.
              // Load all translations for the parent voice selection page.
              final anime =
                  state.matchedLocation == state.uri.path &&
                      state.extra is AnimeWithSources
                  ? state.extra as AnimeWithSources
                  : null;
              return _page(
                context,
                state,
                AppTransitionKind.drillIn,
                VoiceoverScreen(animeWithSources: anime, shikimoriId: id),
              );
            },
            routes: [
              GoRoute(
                path: ':voiceId/episodes',
                name: 'anime-episodes',
                pageBuilder: (context, state) {
                  final id = int.tryParse(state.pathParameters['id'] ?? '');
                  final voiceId = state.pathParameters['voiceId'] ?? '';
                  if (id == null || id <= 0 || voiceId.isEmpty) {
                    return const _RouteError().asPage(context, state);
                  }
                  final anime = state.extra is AnimeWithSources
                      ? state.extra as AnimeWithSources
                      : null;
                  return _page(
                    context,
                    state,
                    AppTransitionKind.drillIn,
                    EpisodesScreen(
                      voiceId: voiceId,
                      animeWithSources: anime,
                      shikimoriId: id,
                      initialEpisodeOrdinal: int.tryParse(
                        state.uri.queryParameters['episode'] ?? '',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/anime/shikimori/:id/related',
        name: 'anime-related',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null || id <= 0) {
            return const _RouteError().asPage(context, state);
          }
          final extra = state.extra;
          final args = extra is RelatedRouteArgs ? extra : null;
          final items =
              args?.items ??
              (extra is List
                  ? extra.whereType<ShikimoriAnime>().toList()
                  : null);
          return _page(
            context,
            state,
            AppTransitionKind.collection,
            RelatedScreen(items: items, shikimoriId: id, title: args?.title),
          );
        },
      ),
      GoRoute(
        path: '/watch/:id/:episode',
        name: 'watch',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          final episode = int.tryParse(state.pathParameters['episode'] ?? '');
          final voice = state.uri.queryParameters['voice'];
          final source = state.extra is AnimeSource
              ? state.extra as AnimeSource
              : null;
          final child =
              (id == null || id <= 0 || episode == null || episode <= 0)
              ? const _RouteError()
              : PlayerScreen(
                  releaseId: id,
                  episodeOrdinal: episode,
                  voiceId: voice,
                  source: source,
                );
          return _page(context, state, AppTransitionKind.playback, child);
        },
      ),
    ],
    errorPageBuilder: (context, state) =>
        const _RouteError().asPage(context, state),
  );
}

String _setupDestination(String? location) {
  final uri = Uri.tryParse(location ?? '/');
  if (uri == null ||
      uri.hasScheme ||
      uri.hasAuthority ||
      !uri.path.startsWith('/') ||
      uri.path == '/welcome') {
    return '/';
  }
  return uri.toString();
}

AppTransitionPage<void> _page(
  BuildContext context,
  GoRouterState state,
  AppTransitionKind kind,
  Widget child,
) => AppTransitionPage<void>(
  context: context,
  state: state,
  kind: kind,
  child: DiscordPresencePage(
    activity: DiscordActivity.forRoute(state.uri),
    child: child,
  ),
);

class _RouteError extends StatelessWidget {
  const _RouteError();

  AppTransitionPage<void> asPage(BuildContext context, GoRouterState state) =>
      _page(context, state, AppTransitionKind.fade, this);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: HolidayOverlay(
        child: AppBackScope(
          onBack: () => context.canPop() ? context.pop() : context.go('/'),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.surface,
                        border: Border.all(
                          color: AppColors.accent.withValues(alpha: 0.25),
                        ),
                      ),
                      child: AppIcon(
                        AppIcons.compass,
                        color: AppColors.accentBright,
                        size: 26,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'страница не найдена',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppFonts.display,
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        letterSpacing: -0.4,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'возможно, ссылка устарела или в адресе опечатка.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 12.5,
                        height: 1.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 20),
                    GradientButton(
                      label: 'на главную',
                      icon: AppIcons.house,
                      onTap: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/');
                        }
                      },
                      height: 44,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
