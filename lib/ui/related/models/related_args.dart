import 'package:anishka/data/models/shikimori_anime.dart';

/// Optional route data; the screen can also load itself from its anime id.
class RelatedArgs {
  const RelatedArgs({required this.items, this.title});

  final List<ShikimoriAnime> items;
  final String? title;
}
