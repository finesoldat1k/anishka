import 'package:anishka/ui/core/widgets/app_refresh.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:anishka/ui/details/widgets/details_refresh_badge.dart';
import 'package:anishka/ui/details/widgets/details_skeleton.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the page content visible while a refresh is in progress.
class DetailsContent extends StatelessWidget {
  const DetailsContent({
    super.key,
    required this.animeId,
    required this.loading,
    required this.refreshing,
    required this.error,
    required this.onRefresh,
    required this.child,
  });

  final int animeId;
  final bool loading;
  final bool refreshing;
  final String? error;
  final RefreshCallback onRefresh;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SkeletonRegion(
    child: SafeArea(
      top: false,
      bottom: false,
      left: false,
      right: false,
      child: Stack(
        children: [
          if (loading && child == null)
            const DetailsSkeleton()
          else if (error != null && child == null)
            Center(
              child: ErrorState(message: error!, onRetry: onRefresh),
            )
          else if (child != null)
            AppRefresh(
              onRefresh: onRefresh,
              child: CustomScrollView(
                key: PageStorageKey('details-$animeId'),
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [child!],
              ),
            )
          else
            const SizedBox.shrink(),
          if (refreshing) const DetailsRefreshBadge(),
        ],
      ),
    ),
  );
}
