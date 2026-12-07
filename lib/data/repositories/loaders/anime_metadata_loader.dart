import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/metadata_provider.dart';
import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/repositories/repository_request_policy.dart';

/// Fetches metadata through provider contracts without owning registry or cache.
class AnimeMetadataLoader {
  const AnimeMetadataLoader({this.timeout = const Duration(seconds: 8)});

  final Duration timeout;
  final RepositoryRequestPolicy _requests = const RepositoryRequestPolicy();

  Future<List<UnifiedMetadata>> loadPopular(
    MetadataProvider provider, {
    required int limit,
    required int page,
    required String order,
    String? status,
    String? kind,
    String query = '',
  }) async {
    if (provider is CatalogMetadataProvider) {
      final items = await _requests.run(
        () => provider.getPopular(
          limit: limit,
          page: page,
          order: order,
          status: status,
          kind: kind,
          query: query,
        ),
        timeout: timeout,
      );
      return List.unmodifiable(
        items.where((item) => item.shikimoriId > 0 || item.id > 0),
      );
    }

    if (query.trim().isNotEmpty) {
      throw const ApiException('источник не поддерживает поиск по каталогу.');
    }
    try {
      return List.unmodifiable(
        await provider.search(query: 'popular', limit: limit).timeout(timeout),
      );
    } catch (_) {
      throw const ApiException('не удалось загрузить каталог.');
    }
  }

  /// Searches fallback providers in parallel and selects by provider priority.
  Future<UnifiedMetadata?> searchDetails({
    required List<MetadataProvider> providers,
    required String title,
  }) async {
    final results = await Future.wait(
      providers.map((provider) async {
        try {
          final items = await provider
              .search(query: title, limit: 5)
              .timeout(timeout);
          return items.where((item) => item.title.isNotEmpty).firstOrNull;
        } catch (_) {
          return null;
        }
      }),
    );
    return results.whereType<UnifiedMetadata>().firstOrNull;
  }

  /// An unavailable enrichment cannot prevent the base details from loading.
  Future<List<UnifiedMetadata>> loadEnrichments({
    required int shikimoriId,
    required List<MetadataProvider> providers,
  }) async {
    final results = await Future.wait(
      providers.map((provider) async {
        try {
          return await provider.getDetails(shikimoriId).timeout(timeout);
        } catch (_) {
          return null;
        }
      }),
    );
    return List.unmodifiable(results.whereType<UnifiedMetadata>());
  }
}
