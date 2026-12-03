import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/repositories/anime_metadata_merger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const merger = AnimeMetadataMerger();

  test(
    'preserves base identity and populated fields while using the route ID',
    () {
      const base = UnifiedMetadata(
        id: 777,
        shikimoriId: 0,
        title: 'Base Title',
        description: 'Base description',
        score: 8.5,
        episodes: 12,
        genres: ['Action'],
        studios: ['Base studio'],
        trailerUrl: 'https://video.example/trailer',
      );
      final result = merger.merge(
        shikimoriId: 42,
        base: base,
        enrichments: [
          base.copyWith(
            id: 123,
            shikimoriId: 123,
            title: 'Other Title',
            description: 'Other description',
            score: 1,
            episodes: 100,
            genres: ['Horror'],
            studios: ['Other studio'],
          ),
        ],
      );

      expect(result.toJson(), {...base.toJson(), 'shikimoriId': 42});
      expect(base.shikimoriId, 0);
    },
  );

  test('fills missing fields from the first provider that supplies them', () {
    const base = UnifiedMetadata(id: 42, shikimoriId: 42, title: 'Base Title');
    final result = merger.merge(
      shikimoriId: 42,
      base: base,
      enrichments: [
        base.copyWith(
          description: 'First description',
          year: 2020,
          genres: ['Action'],
        ),
        base.copyWith(
          description: 'Later description',
          year: 2025,
          posterUrl: 'https://images.example/poster.jpg',
          studios: ['Fallback studio'],
          genres: ['Horror'],
        ),
      ],
    );

    expect(result.description, 'First description');
    expect(result.year, 2020);
    expect(result.posterUrl, 'https://images.example/poster.jpg');
    expect(result.genres, ['Action']);
    expect(result.studios, ['Fallback studio']);
  });

  test(
    'deduplicates screenshots in discovery order without changing inputs',
    () {
      final screenshots = ['base', 'shared'];
      final genres = ['Action'];
      final base = UnifiedMetadata(
        id: 42,
        shikimoriId: 42,
        title: 'Base',
        screenshots: screenshots,
      );
      final result = merger.merge(
        shikimoriId: 42,
        base: base,
        screenshots: ['shared', 'endpoint'],
        enrichments: [
          base.copyWith(screenshots: ['endpoint', 'fallback'], genres: genres),
        ],
      );

      expect(result.screenshots, ['base', 'shared', 'endpoint', 'fallback']);
      expect(screenshots, ['base', 'shared']);
      screenshots.add('late screenshot');
      genres.add('late genre');
      expect(result.screenshots, hasLength(4));
      expect(result.genres, ['Action']);
      expect(() => result.screenshots.clear(), throwsUnsupportedError);
      expect(() => result.genres.clear(), throwsUnsupportedError);
    },
  );

  test('keeps complete base metadata when enrichment is unavailable', () {
    const base = UnifiedMetadata(
      id: 42,
      shikimoriId: 42,
      title: 'Base',
      englishTitle: 'English',
      synopsis: 'Synopsis',
      franchise: 'test',
      trailerSite: 'youtube',
    );

    expect(
      merger.merge(shikimoriId: 42, base: base, enrichments: const []).toJson(),
      base.toJson(),
    );
  });
}
