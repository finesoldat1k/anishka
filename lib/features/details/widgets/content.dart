import 'package:material_ui/material_ui.dart';

import '../../../ui/widgets/app_refresh.dart';
import '../../../ui/widgets/skeleton.dart';
import '../../../ui/widgets/state_views.dart';
import 'details_skeleton.dart';
import 'status.dart';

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
