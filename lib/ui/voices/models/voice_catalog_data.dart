import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/translation.dart';

/// Ordered and filtered sources grouped for the voice catalog.
class VoiceCatalogData {
  factory VoiceCatalogData({
    required List<AnimeSource> sources,
    required List<String> preferredSourceOrder,
    required int Function(TranslationInfo translation) translationPriority,
    required bool Function(AnimeSource source) matchesFilters,
  }) {
    final orderedSources = List<AnimeSource>.of(sources);
    final providerOrder = {
      for (final (i, id) in preferredSourceOrder.indexed) id: i,
    };
    final sourceOrder = {
      for (final (i, source) in orderedSources.indexed) source: i,
    };
    orderedSources.sort((a, b) {
      final byProvider = (providerOrder[a.sourceType] ?? providerOrder.length)
          .compareTo(providerOrder[b.sourceType] ?? providerOrder.length);
      if (byProvider != 0) return byProvider;
      final preference = translationPriority(a.voiceover.translation)
          .compareTo(translationPriority(b.voiceover.translation));
      return preference != 0
          ? preference
          : sourceOrder[a]!.compareTo(sourceOrder[b]!);
    });
    final filtered = orderedSources.where(matchesFilters).toList();

    final groupsBySource = <String, List<AnimeSource>>{};
    for (final source in orderedSources) {
      groupsBySource.putIfAbsent(source.sourceType, () => []).add(source);
    }
    final filteredBySource = <String, List<AnimeSource>>{};
    for (final source in filtered) {
      filteredBySource.putIfAbsent(source.sourceType, () => []).add(source);
    }
    final sourceIds = groupsBySource.keys.toList()
      ..sort((a, b) {
        final byProvider = (providerOrder[a] ?? providerOrder.length).compareTo(
          providerOrder[b] ?? providerOrder.length,
        );
        if (byProvider != 0) return byProvider;
        return a.compareTo(b);
      });
    final groups = [
      for (final id in sourceIds)
        if ((filteredBySource[id] ?? <AnimeSource>[]).isNotEmpty)
          VoiceGroup(
            id: id,
            name: _sourceDisplayName(id),
            sources: groupsBySource[id]!,
            visibleSources: filteredBySource[id]!,
          ),
    ];

    return VoiceCatalogData._(
      sources: orderedSources,
      filteredSources: filtered,
      groups: groups,
    );
  }

  const VoiceCatalogData._({
    required this.sources,
    required this.filteredSources,
    required this.groups,
  });

  final List<AnimeSource> sources;
  final List<AnimeSource> filteredSources;
  final List<VoiceGroup> groups;
}

class VoiceGroup {
  const VoiceGroup({
    required this.id,
    required this.name,
    required this.sources,
    required this.visibleSources,
  });

  final String id;
  final String name;
  final List<AnimeSource> sources;
  final List<AnimeSource> visibleSources;
}

String _sourceDisplayName(String id) => switch (id.toLowerCase()) {
  'anilibria' => 'anilibria',
  'yani' => 'yani',
  'kodik' => 'kodik',
  'hdrezka' => 'hdrezka',
  'animevost' => 'animevost',
  'sameband' => 'sameband',
  'anilibme' => 'anilib.me',
  'sibnet' => 'sibnet',
  _ => id.toLowerCase(),
};
