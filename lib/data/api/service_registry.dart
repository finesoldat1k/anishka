// Core API service registry and provider interfaces.
import 'package:anishka/data/api/metadata/metadata_provider.dart';
import 'package:anishka/data/api/sources/source_provider.dart';

export 'package:anishka/data/api/metadata/metadata_provider.dart';
export 'package:anishka/data/api/metadata/unified_metadata.dart';
export 'package:anishka/data/api/sources/source_provider.dart';
export 'package:anishka/data/api/sources/unified_source.dart';

/// Unified registry for all API services (metadata + sources).
class ApiServiceRegistry {
  ApiServiceRegistry({
    required MetadataProviderRegistry metadata,
    required SourceProviderRegistry sources,
  }) {
    reconfigure(metadata: metadata, sources: sources);
  }

  late MetadataProviderRegistry _metadata;
  late SourceProviderRegistry _sources;
  int _sourceRevision = 0;
  int get sourceRevision => _sourceRevision;
  MetadataProviderRegistry get metadata => _metadata;
  SourceProviderRegistry get sources => _sources;

  /// Existing repositories keep this registry reference when settings change.
  void reconfigure({
    required MetadataProviderRegistry metadata,
    required SourceProviderRegistry sources,
  }) {
    _metadata = metadata;
    _sources = sources;
    _sourceRevision++;
  }

  /// All metadata providers (enabled + disabled).
  List<MetadataProvider> get allMetadata => metadata.all;

  /// All source providers (enabled + disabled).
  List<SourceProvider> get allSources => sources.all;

  /// Currently enabled metadata providers.
  List<MetadataProvider> get enabledMetadata => metadata.enabled;

  /// Currently enabled source providers.
  List<SourceProvider> get enabledSources => sources.enabled;

  /// Check if a metadata provider is enabled.
  bool isMetadataEnabled(String id) => metadata.isEnabled(id);

  /// Check if a source provider is enabled.
  bool isSourceEnabled(String id) => sources.isEnabled(id);

  /// Enable/disable metadata provider.
  void setMetadataEnabled(String id, bool enabled) {
    if (enabled) {
      metadata.enable(id);
    } else {
      metadata.disable(id);
    }
  }

  /// Enable/disable source provider.
  void setSourceEnabled(String id, bool enabled) {
    if (enabled) {
      sources.enable(id);
    } else {
      sources.disable(id);
    }
  }

  /// Get metadata provider by ID.
  MetadataProvider? getMetadataProvider(String id) => metadata.getById(id);

  /// Get source provider by ID.
  SourceProvider? getSourceProvider(String id) => sources.getById(id);

  /// Report successful provider usage - moves it to front for future calls.
  void reportMetadataSuccess(String providerId) {
    metadata.reportSuccess(providerId);
  }

  /// Report failed provider usage.
  void reportMetadataFailure(String providerId) {
    metadata.reportFailure(providerId);
  }

  /// Reorder metadata providers - move from oldIndex to newIndex.
  void reorderMetadata(int oldIndex, int newIndex) {
    metadata.reorder(oldIndex, newIndex);
  }

  /// Reorder source providers - move from oldIndex to newIndex.
  void reorderSources(int oldIndex, int newIndex) {
    sources.reorder(oldIndex, newIndex);
  }
}
