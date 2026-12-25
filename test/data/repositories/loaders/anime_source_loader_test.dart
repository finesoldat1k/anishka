import 'dart:async';

import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/api/sources/source_provider.dart';
import 'package:anishka/data/api/sources/unified_source.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/repositories/loaders/anime_source_loader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const loader = AnimeSourceLoader();
  const metadata = UnifiedMetadata(
    id: 42,
    shikimoriId: 42,
    title: 'Синий экзорцист',
    englishTitle: 'Blue Exorcist',
    japaneseTitle: '青の祓魔師',
  );

  test(
    'prefers canonical ID lookup without searching or reloading episodes',
    () async {
      final ready = _source('ready');
      final provider = _SourceProvider(onLookup: (_, _) async => [ready]);

      final sources = await loader.load(
        shikimoriId: 42,
        providers: [provider],
        metadata: metadata,
      );

      expect(sources.single.id, ready.id);
      expect(sources.single, isNot(same(ready)));
      expect(provider.lookups, [(42, metadata.title)]);
      expect(provider.searches, isEmpty);
      expect(provider.details, isEmpty);
    },
  );

  test(
    'expands lightweight sources and retains other tracks after failure',
    () async {
      final provider = _SourceProvider(
        onLookup: (_, _) async => [
          _source('broken', ready: false),
          _source('lazy', ready: false),
          _source('ready'),
          _source('empty', ready: false),
        ],
        onDetails: (id) async {
          if (id == 'broken') throw StateError('offline');
          return _source(id, ready: id != 'empty');
        },
      );

      final sources = await loader.load(shikimoriId: 42, providers: [provider]);

      expect(sources.map((source) => source.id), ['lazy', 'ready']);
      expect(provider.details, ['broken', 'lazy', 'empty']);
      expect(provider.searches, isEmpty);
    },
  );

  test('falls back across title variants and expands the best match', () async {
    final provider = _SourceProvider(
      onLookup: (_, _) async => throw StateError('ID mapping unavailable'),
      onSearch: (query) async {
        if (query == metadata.title) throw StateError('search unavailable');
        return [
          _source('partial', title: 'Blue Exorcist II'),
          _source('unrelated', title: 'Naruto'),
          _source('exact', title: 'Blue Exorcist [1080p] (TV)', ready: false),
        ];
      },
      onDetails: (id) async => _source(id),
    );

    final sources = await loader.load(
      shikimoriId: 42,
      providers: [provider],
      metadata: metadata,
    );

    expect(sources.single.id, 'exact');
    expect(provider.searches, [metadata.title, metadata.englishTitle]);
    expect(provider.details, ['exact']);
  });

  test(
    'continues to another title when the first match has no episodes',
    () async {
      final provider = _SourceProvider(
        onSearch: (query) async => [
          _source(query, title: query, ready: query == metadata.englishTitle),
        ],
        onDetails: (_) async => null,
      );

      final sources = await loader.load(
        shikimoriId: 42,
        providers: [provider],
        metadata: metadata,
      );

      expect(sources.single.id, metadata.englishTitle);
      expect(provider.searches, [metadata.title, metadata.englishTitle]);
      expect(provider.details, [metadata.title]);
    },
  );

  test('rejects unrelated search results', () async {
    final provider = _SourceProvider(
      onSearch: (_) async => [
        _source('unrelated', title: 'Naruto'),
        _source('empty', title: '[1080p]'),
      ],
    );

    expect(
      await loader.load(
        shikimoriId: 42,
        providers: [provider],
        metadata: metadata,
      ),
      isEmpty,
    );
    expect(provider.details, isEmpty);
  });

  test('trims titles and removes case-insensitive duplicate queries', () async {
    final provider = _SourceProvider();

    await loader.load(
      shikimoriId: 42,
      providers: [provider],
      metadata: metadata.copyWith(
        title: '  Синий экзорцист  ',
        englishTitle: 'синий ЭКЗОРЦИСТ',
        japaneseTitle: '   ',
      ),
      nameHint: '  Blue Exorcist  ',
    );

    expect(provider.searches, ['Синий экзорцист', 'Blue Exorcist']);
  });

  test('keeps the romanized season name through the details cache for title lookups', () async {
    const season = UnifiedMetadata(
      id: 59088,
      shikimoriId: 59088,
      title: 'Токийские мстители: Битва трёх небожителей',
      romajiTitle: 'Tokyo Revengers: Santen Sensou-hen',
      englishTitle: 'Tokyo Revengers: War of the Three Titans Arc',
    );
    final provider = _MultiTitleProvider(onFind: (_, _) async => []);
    await loader.load(
      shikimoriId: 59088,
      providers: [provider],
      metadata: UnifiedMetadata.fromJson(season.toJson()).immutableSnapshot(),
    );
    expect(provider.requests.single.$2, [
      season.title,
      season.romajiTitle,
      season.englishTitle,
    ]);
  });

  test('bounds generic fallback to three title queries', () async {
    final provider = _SourceProvider();

    await loader.load(
      shikimoriId: 42,
      providers: [provider],
      metadata: metadata,
      nameHint: 'Another alias',
    );

    expect(provider.searches, [
      metadata.title,
      metadata.englishTitle,
      metadata.japaneseTitle,
    ]);
  });

  test('uses a name hint when metadata is unavailable', () async {
    final provider = _SourceProvider(
      onSearch: (query) async => [_source('hint', title: query)],
    );

    final sources = await loader.load(
      shikimoriId: 42,
      providers: [provider],
      nameHint: '  Blue Exorcist ',
    );

    expect(sources.single.id, 'hint');
    expect(provider.lookups, [(42, 'Blue Exorcist')]);
    expect(provider.searches, ['Blue Exorcist']);
  });

  test(
    'keeps provider and track order when responses finish in reverse',
    () async {
      final firstResponse = Completer<List<UnifiedSource>>();
      final secondResponse = Completer<List<UnifiedSource>>();
      final first = _SourceProvider(
        id: 'first',
        onLookup: (_, _) => firstResponse.future,
      );
      final second = _SourceProvider(
        id: 'second',
        onLookup: (_, _) => secondResponse.future,
      );
      final loading = loader.load(shikimoriId: 42, providers: [first, second]);
      expect(first.lookups, hasLength(1));
      expect(second.lookups, hasLength(1));

      secondResponse.complete([_source('second-track', providerId: 'second')]);
      await pumpEventQueue();
      firstResponse.complete([
        _source('first-track-b', providerId: 'first'),
        _source('first-track-a', providerId: 'first'),
      ]);

      final sources = await loading;
      expect(sources.map((source) => source.id), [
        'first-track-b',
        'first-track-a',
        'second-track',
      ]);
      expect(() => sources.clear(), throwsUnsupportedError);
    },
  );

  test('snapshots nested source collections returned by a provider', () async {
    final streamHeaders = {'Referer': 'https://provider.example/before'};
    final subtitleHeaders = {'Authorization': 'before'};
    final subtitles = [
      SubtitleSource(
        url: 'https://provider.example/subtitles.vtt',
        title: 'Русские субтитры',
        headers: subtitleHeaders,
      ),
    ];
    final episodes = [
      UnifiedEpisode(
        id: 'episode-1',
        ordinal: 1,
        title: 'Серия 1',
        streamHeaders: streamHeaders,
        subtitles: subtitles,
      ),
    ];
    final provided = UnifiedSource(
      id: 'mutable',
      providerId: 'test',
      title: 'Blue Exorcist',
      episodes: episodes,
    );
    final provider = _SourceProvider(onLookup: (_, _) async => [provided]);

    final sources = await loader.load(shikimoriId: 42, providers: [provider]);
    final episode = sources.single.episodes.single;

    episodes.add(
      const UnifiedEpisode(id: 'episode-2', ordinal: 2, title: 'Серия 2'),
    );
    streamHeaders['Referer'] = 'https://provider.example/after';
    subtitleHeaders['Authorization'] = 'after';
    subtitles.clear();

    expect(sources.single.episodes, hasLength(1));
    expect(episode.streamHeaders['Referer'], 'https://provider.example/before');
    expect(episode.subtitles, hasLength(1));
    expect(episode.subtitles.single.headers['Authorization'], 'before');
    expect(() => sources.clear(), throwsUnsupportedError);
    expect(() => sources.single.episodes.clear(), throwsUnsupportedError);
    expect(() => episode.streamHeaders.clear(), throwsUnsupportedError);
    expect(() => episode.subtitles.clear(), throwsUnsupportedError);
    expect(
      () => episode.subtitles.single.headers.clear(),
      throwsUnsupportedError,
    );
  });

  test('snapshots nested collections from multi-title providers', () async {
    final headers = {'Origin': 'https://provider.example'};
    final episodes = [
      UnifiedEpisode(
        id: 'episode-1',
        ordinal: 1,
        title: 'Серия 1',
        streamHeaders: headers,
      ),
    ];
    final provided = UnifiedSource(
      id: 'multi-title',
      providerId: 'test',
      title: 'Blue Exorcist',
      episodes: episodes,
    );
    final provider = _MultiTitleProvider(onFind: (_, _) async => [provided]);

    final sources = await loader.load(shikimoriId: 42, providers: [provider]);
    headers['Origin'] = 'https://changed.example';
    episodes.clear();

    expect(sources.single.episodes, hasLength(1));
    expect(
      sources.single.episodes.single.streamHeaders['Origin'],
      'https://provider.example',
    );
    expect(
      () => sources.single.episodes.single.streamHeaders.clear(),
      throwsUnsupportedError,
    );
  });

  test(
    'provider failures do not discard sources from a working provider',
    () async {
      final broken = _SourceProvider(
        onLookup: (_, _) async => throw StateError('offline'),
        onSearch: (_) async => throw StateError('offline'),
      );
      final brokenMultiTitle = _MultiTitleProvider(
        onFind: (_, _) async => throw StateError('offline'),
      );
      final working = _SourceProvider(
        onLookup: (_, _) async => [_source('ready')],
      );

      final sources = await loader.load(
        shikimoriId: 42,
        providers: [broken, brokenMultiTitle, working],
        metadata: metadata,
      );

      expect(sources.single.id, 'ready');
    },
  );

  for (final failedStep in ['lookup', 'search', 'details', 'multi-title']) {
    test('an unrecovered $failedStep error is not an empty result', () async {
      final error = StateError('$failedStep unavailable');
      final SourceProvider provider = failedStep == 'multi-title'
          ? _MultiTitleProvider(onFind: (_, _) async => throw error)
          : _SourceProvider(
              onLookup: (_, _) async {
                if (failedStep == 'lookup') throw error;
                return failedStep == 'details'
                    ? [_source('lazy', ready: false)]
                    : [];
              },
              onSearch: (_) async {
                if (failedStep == 'search') throw error;
                return [];
              },
              onDetails: (_) async => throw error,
            );

      await expectLater(
        loader.load(shikimoriId: 42, providers: [provider], metadata: metadata),
        throwsA(same(error)),
      );
    });
  }

  test('an empty provider cannot hide another provider failure', () async {
    final error = TimeoutException('source unavailable');
    final broken = _MultiTitleProvider(onFind: (_, _) async => throw error);
    final empty = _SourceProvider();

    await expectLater(
      loader.load(
        shikimoriId: 42,
        providers: [broken, empty],
        metadata: metadata,
      ),
      throwsA(same(error)),
    );
  });

  test(
    'multi-title capability receives all aliases and owns source expansion',
    () async {
      final provider = _MultiTitleProvider(
        onFind: (_, _) async => [_source('studio-b'), _source('studio-a')],
      );

      final sources = await loader.load(
        shikimoriId: 42,
        providers: [provider],
        metadata: metadata,
        nameHint: '  Another alias  ',
      );

      expect(sources.map((source) => source.id), ['studio-b', 'studio-a']);
      expect(provider.requests.single.$1, 42);
      expect(provider.requests.single.$2, [
        metadata.title,
        metadata.englishTitle,
        metadata.japaneseTitle,
        'Another alias',
      ]);
      expect(provider.lookups, isEmpty);
      expect(provider.searches, isEmpty);
      expect(provider.details, isEmpty);
    },
  );

  test(
    'null or empty multi-title results do not start generic lookup',
    () async {
      for (final result in [null, <UnifiedSource>[]]) {
        final provider = _MultiTitleProvider(onFind: (_, _) async => result);

        expect(
          await loader.load(
            shikimoriId: 42,
            providers: [provider],
            metadata: metadata,
          ),
          isEmpty,
        );
        expect(provider.lookups, isEmpty);
        expect(provider.searches, isEmpty);
      }
    },
  );
}

UnifiedSource _source(
  String id, {
  String providerId = 'test',
  String title = 'Blue Exorcist',
  bool ready = true,
}) => UnifiedSource(
  id: id,
  providerId: providerId,
  title: title,
  episodes: ready
      ? [UnifiedEpisode(id: '$id-1', ordinal: 1, title: '1')]
      : const [],
);

class _SourceProvider implements SourceProvider {
  _SourceProvider({
    this.id = 'test',
    this.onLookup,
    this.onSearch,
    this.onDetails,
  });

  @override
  final String id;

  @override
  String get displayName => id;

  final Future<List<UnifiedSource>> Function(int, String?)? onLookup;
  final Future<List<UnifiedSource>> Function(String)? onSearch;
  final Future<UnifiedSource?> Function(String)? onDetails;
  final lookups = <(int, String?)>[];
  final searches = <String>[];
  final details = <String>[];

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async {
    lookups.add((shikimoriId, nameHint));
    final lookup = onLookup;
    return lookup == null ? const [] : lookup(shikimoriId, nameHint);
  }

  @override
  Future<UnifiedSource?> getSource(String sourceId) async {
    details.add(sourceId);
    return onDetails?.call(sourceId);
  }

  @override
  Future<List<UnifiedSource>> search(String query) async {
    searches.add(query);
    final search = onSearch;
    return search == null ? const [] : search(query);
  }
}

class _MultiTitleProvider extends _SourceProvider
    implements MultiTitleSourceProvider {
  _MultiTitleProvider({required this.onFind});

  final Future<List<UnifiedSource>?> Function(int, List<String>) onFind;
  final requests = <(int, List<String>)>[];

  @override
  Future<List<UnifiedSource>?> findSources(
    int shikimoriId, {
    required List<String> queries,
  }) {
    requests.add((shikimoriId, queries));
    return onFind(shikimoriId, queries);
  }
}
