import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

enum AppTransitionKind {
  fade(220, 160),
  search(260, 180),
  details(360, 240),
  drillIn(300, 220),
  collection(300, 220),
  settings(320, 220),
  playback(220, 160);

  const AppTransitionKind(this._enterMilliseconds, this._exitMilliseconds);

  final int _enterMilliseconds;
  final int _exitMilliseconds;

  Duration get enterDuration => Duration(milliseconds: _enterMilliseconds);
  Duration get exitDuration => Duration(milliseconds: _exitMilliseconds);
}

/// Route motion follows the destination while search keeps its header anchored.
class AppTransitionPage<T> extends CustomTransitionPage<T> {
  AppTransitionPage({
    required BuildContext context,
    required GoRouterState state,
    required this.kind,
    required super.child,
  }) : super(
         key: state.pageKey,
         name: state.name,
         transitionDuration: _reducedMotion(context)
             ? Duration.zero
             : kind.enterDuration,
         reverseTransitionDuration: _reducedMotion(context)
             ? Duration.zero
             : kind.exitDuration,
         transitionsBuilder: (context, animation, secondaryAnimation, child) =>
             _PageTransition(animation: animation, kind: kind, child: child),
       );

  final AppTransitionKind kind;
}

bool _reducedMotion(BuildContext context) {
  final media = MediaQuery.maybeOf(context);
  return media?.disableAnimations == true ||
      media?.accessibleNavigation == true;
}

class _PageTransition extends StatelessWidget {
  const _PageTransition({
    required this.animation,
    required this.kind,
    required this.child,
  });

  final Animation<double> animation;
  final AppTransitionKind kind;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (_reducedMotion(context)) return child;
    final progress = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    final fade = FadeTransition(opacity: progress, child: child);
    if (kind == AppTransitionKind.fade ||
        kind == AppTransitionKind.search ||
        kind == AppTransitionKind.playback) {
      return fade;
    }
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    return AnimatedBuilder(
      animation: progress,
      child: fade,
      builder: (context, child) {
        final remaining = 1 - progress.value;
        return switch (kind) {
          AppTransitionKind.details => Transform.scale(
            scale: 1 - 0.025 * remaining,
            alignment: const Alignment(0, -0.6),
            child: child,
          ),
          AppTransitionKind.drillIn => Transform.translate(
            offset: Offset(direction * 36 * remaining, 0),
            child: child,
          ),
          AppTransitionKind.collection => Transform.translate(
            offset: Offset(0, 24 * remaining),
            child: child,
          ),
          AppTransitionKind.settings => Transform.translate(
            offset: Offset(0, 28 * remaining),
            child: Transform.scale(
              scale: 1 - 0.012 * remaining,
              alignment: Alignment.topCenter,
              child: child,
            ),
          ),
          _ => child!,
        };
      },
    );
  }
}
