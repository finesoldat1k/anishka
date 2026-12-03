import 'package:anishka/data/api/metadata/poster_provider.dart';
import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/models/shikimori_anime.dart';

/// Fills missing artwork without changing the anime's identity or other fields.
class AnimePosterEnricher {
  const AnimePosterEnricher({this.provider});

  final PosterProvider? provider;

  Future<List<ShikimoriAnime>> enrichCards(List<ShikimoriAnime> items) async {
    final posters = await _loadPosters(
      items.where((item) => item.posterUrl == null).map((item) => item.id),
    );
    if (posters.isEmpty) return items;
    return [
      for (final item in items)
        if (item.posterUrl == null && posters[item.id] != null)
          item.copyWith(
            image: ShikimoriImage(
              original: posters[item.id],
              preview: posters[item.id],
              x96: posters[item.id],
              x48: posters[item.id],
            ),
          )
        else
          item,
    ];
  }

  Future<UnifiedMetadata> enrichDetails(UnifiedMetadata value) async {
    if (value.posterUrl != null) return value;
    final posters = await _loadPosters([value.shikimoriId]);
    final poster = posters[value.shikimoriId];
    return poster == null ? value : value.copyWith(posterUrl: poster);
  }

  Future<List<UnifiedMetadata>> enrichMetadata(
    List<UnifiedMetadata> items,
  ) async {
    final posters = await _loadPosters(
      items
          .where((item) => item.posterUrl == null)
          .map((item) => item.shikimoriId),
    );
    if (posters.isEmpty) return items;
    return [
      for (final item in items)
        if (item.posterUrl == null && posters[item.shikimoriId] != null)
          item.copyWith(posterUrl: posters[item.shikimoriId])
        else
          item,
    ];
  }

  Future<Map<int, String>> _loadPosters(Iterable<int> ids) async {
    final posterProvider = provider;
    if (posterProvider == null) return const {};
    final wanted = ids.where((id) => id > 0).toSet();
    if (wanted.isEmpty) return const {};
    try {
      final posters = await posterProvider
          .postersForIds(wanted)
          .timeout(const Duration(seconds: 4));
      return {
        for (final entry in posters.entries)
          if (wanted.contains(entry.key) && entry.value.isNotEmpty)
            entry.key: entry.value,
      };
    } catch (_) {
      // Optional artwork must not turn a successful metadata load into an error.
      return const {};
    }
  }
}
