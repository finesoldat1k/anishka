import 'package:anishka/data/models/shikimori_anime.dart';

/// Optional data passed to the related-releases route.
///
/// Route arguments are shared by the router and the screens that create the
/// route, so they live in the shared navigation layer rather than in one
/// feature's directory.
class RelatedRouteArgs {
  const RelatedRouteArgs({required this.items, this.title});

  final List<ShikimoriAnime> items;
  final String? title;
}
