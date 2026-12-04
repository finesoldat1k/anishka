import 'dart:async';

import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/api/sources/source_provider.dart';
import 'package:anishka/data/api/sources/unified_source.dart';
import 'package:anishka/utils/normalize_title.dart';

/// Discovers playable sources without owning metadata loading or caches.
class AnimeSourceLoader {
  const AnimeSourceLoader();

  static const _providerTimeout = Duration(seconds: 20);

  /// Loads providers in parallel while retaining their priority and track order.
  Future<List<UnifiedSource>> load({
    required int shikimoriId,
    required List<SourceProvider> providers,
    UnifiedMetadata? metadata,
    String? nameHint,
  }) async {
    final queries = _searchQueries(metadata, nameHint);
    final results = await Future.wait(
      providers.map((provider) async {
        try {
          return await _loadFromProvider(
            provider,
            shikimoriId,
            metadata,
            queries,
          );
        } catch (_) {
          // One unavailable provider must not discard the others' sources.
          return const <UnifiedSource>[];
        }
      }),
    );

    // Future.wait preserves input order, regardless of completion order.
    return List.unmodifiable(
      results
          .expand((sources) => sources)
          .map((source) => source.immutableSnapshot()),
    );
  }

  List<String> _searchQueries(UnifiedMetadata? metadata, String? nameHint) {
    final queries = <String>[];
    final seen = <String>{};
    for (final value in [
      metadata?.title,
      metadata?.englishTitle,
      metadata?.japaneseTitle,
      nameHint,
    ]) {
      final text = value?.trim() ?? '';
      if (text.isNotEmpty && seen.add(text.toLowerCase())) queries.add(text);
    }
    return List.unmodifiable(queries);
  }

  Future<List<UnifiedSource>> _loadFromProvider(
    SourceProvider provider,
    int shikimoriId,
    UnifiedMetadata? metadata,
    List<String> queries,
  ) async {
    final deadline = DateTime.now().add(_providerTimeout);
    if (provider is MultiTitleSourceProvider) {
      return await provider
              .findSources(shikimoriId, queries: queries)
              .timeout(_providerTimeout) ??
          const [];
    }

    final hint = metadata?.title ?? (queries.isEmpty ? null : queries.first);

    // Prefer canonical IDs over a title search that might match another season.
    try {
      final found = await _withinDeadline(
        () => provider.findByShikimoriId(shikimoriId, nameHint: hint),
        deadline,
      );
      final usable = await _expandSources(provider, found, deadline);
      if (usable.isNotEmpty) return usable;
    } catch (_) {
      // Fall back to title search.
    }

    for (final query in queries.take(3)) {
      if (!deadline.isAfter(DateTime.now())) break;
      try {
        final results = await _withinDeadline(
          () => provider.search(query),
          deadline,
        );
        final best = _bestTitleMatch(results, query, metadata);
        if (best == null) continue;
        final expanded = await _expandSource(provider, best, deadline);
        if (expanded != null && expanded.episodes.isNotEmpty) {
          return [expanded];
        }
      } catch (_) {
        // Try the next title variant within the same provider deadline.
      }
    }
    return const [];
  }

  Future<List<UnifiedSource>> _expandSources(
    SourceProvider provider,
    List<UnifiedSource> sources,
    DateTime deadline,
  ) async {
    final result = <UnifiedSource>[];
    for (final source in sources) {
      final expanded = await _expandSource(provider, source, deadline);
      if (expanded != null && expanded.episodes.isNotEmpty) {
        result.add(expanded);
      }
    }
    return result;
  }

  Future<UnifiedSource?> _expandSource(
    SourceProvider provider,
    UnifiedSource source,
    DateTime deadline,
  ) async {
    if (source.episodes.isNotEmpty) return source;
    try {
      final full = await _withinDeadline(
        () => provider.getSource(source.id),
        deadline,
      );
      if (full != null) return full;
    } catch (_) {
      // Other sources or title variants may still be usable.
    }
    return source;
  }

  Future<T> _withinDeadline<T>(Future<T> Function() action, DateTime deadline) {
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      throw TimeoutException('source lookup timed out');
    }
    return action().timeout(remaining);
  }

  UnifiedSource? _bestTitleMatch(
    List<UnifiedSource> sources,
    String query,
    UnifiedMetadata? metadata,
  ) {
    if (sources.isEmpty) return null;
    final targets = <String>[
      if (metadata != null) ...[
        metadata.title,
        if (metadata.englishTitle != null) metadata.englishTitle!,
        if (metadata.japaneseTitle != null) metadata.japaneseTitle!,
      ],
      query,
    ].map(normalizeTitle).where((item) => item.isNotEmpty).toSet().toList();

    UnifiedSource? best;
    var bestScore = 0;
    for (final source in sources) {
      final title = normalizeTitle(source.title);
      if (title.isEmpty) continue;
      for (final target in targets) {
        final int score;
        if (title == target) {
          score = 100;
        } else if (title.contains(target) || target.contains(title)) {
          score = 60;
        } else {
          final left = title.split(' ').toSet();
          final right = target.split(' ').toSet();
          score = left.intersection(right).length * 10;
        }
        if (score > bestScore) {
          bestScore = score;
          best = source;
        }
      }
    }
    return best;
  }
}
