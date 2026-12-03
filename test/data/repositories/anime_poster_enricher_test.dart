import 'package:anishka/data/api/metadata/poster_provider.dart';
import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/anime_poster_enricher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const missing = UnifiedMetadata(
    id: 777,
    shikimoriId: 42,
    title: 'Test Anime',
  );

  test('card artwork is batched and existing posters are preserved', () async {
    final provider = _Posters(
      (_) async => {42: 'https://images.example/fallback.jpg'},
    );
    final enricher = AnimePosterEnricher(provider: provider);
    final missingCard = ShikimoriAnime.fromJson({'id': 42, 'name': 'Missing'});
    final existingCard = ShikimoriAnime.fromJson({
      'id': 50,
      'name': 'Existing',
      'image': {'original': 'https://images.example/existing.jpg'},
    });

    final cards = await enricher.enrichCards([
      missingCard,
      existingCard,
      missingCard,
    ]);

    expect(provider.requests, [
      [42],
    ]);
    expect(cards.map((item) => item.id), [42, 50, 42]);
    expect(cards.first.posterUrl, 'https://images.example/fallback.jpg');
    expect(cards[1], same(existingCard));
    expect(missingCard.posterUrl, isNull);
  });

  test('metadata artwork uses canonical IDs and ignores unknown IDs', () async {
    final provider = _Posters(
      (_) async => {
        42: 'https://images.example/canonical.jpg',
        777: 'https://images.example/provider.jpg',
      },
    );
    final enricher = AnimePosterEnricher(provider: provider);
    final unknown = missing.copyWith(id: 999, shikimoriId: 0);

    final results = await enricher.enrichMetadata([missing, unknown]);
    final details = await enricher.enrichDetails(missing);

    expect(provider.requests, [
      [42],
      [42],
    ]);
    expect(results.first.id, 777);
    expect(results.first.shikimoriId, 42);
    expect(results.first.posterUrl, 'https://images.example/canonical.jpg');
    expect(results.last, same(unknown));
    expect(details.posterUrl, results.first.posterUrl);
  });

  test(
    'optional artwork failures keep the original metadata and cards',
    () async {
      final provider = _Posters(
        (_) async => throw StateError('artwork offline'),
      );
      final enricher = AnimePosterEnricher(provider: provider);
      final cards = [
        ShikimoriAnime.fromJson({'id': 42, 'name': 'Missing'}),
      ];
      final metadata = [missing];

      expect(await enricher.enrichCards(cards), same(cards));
      expect(await enricher.enrichMetadata(metadata), same(metadata));
      expect(await enricher.enrichDetails(missing), same(missing));
    },
  );

  test(
    'absent providers and already populated posters do not request artwork',
    () async {
      final provider = _Posters(
        (_) async => throw StateError('must not be requested'),
      );
      final enricher = AnimePosterEnricher(provider: provider);
      final existing = missing.copyWith(
        posterUrl: 'https://images.example/existing.jpg',
      );

      expect(await enricher.enrichDetails(existing), same(existing));
      expect(await enricher.enrichMetadata([existing]), [same(existing)]);
      expect(await enricher.enrichMetadata(const []), isEmpty);
      expect(
        await const AnimePosterEnricher().enrichDetails(missing),
        same(missing),
      );
      expect(provider.requests, isEmpty);
    },
  );

  test('empty poster responses do not replace missing-image state', () async {
    final provider = _Posters((_) async => {42: ''});
    final enricher = AnimePosterEnricher(provider: provider);

    expect(await enricher.enrichDetails(missing), same(missing));
    expect((await enricher.enrichMetadata([missing])).single, same(missing));
  });
}

class _Posters implements PosterProvider {
  _Posters(this.load);

  final Future<Map<int, String>> Function(Iterable<int>) load;
  final requests = <List<int>>[];

  @override
  Future<Map<int, String>> postersForIds(Iterable<int> ids) {
    requests.add(ids.toList());
    return load(ids);
  }
}
