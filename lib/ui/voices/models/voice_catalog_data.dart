import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/models/voiceover_brand.dart';
import 'package:anishka/data/storage/library_store.dart';

typedef VoiceLibrary = ({String id, String name, int count});
typedef VoiceChoice = ({AnimeSource source, String title, int? lastEpisode});

/// Libraries are ordered by usage. Only the active library participates in
/// filtering, and each row retains the provider's own episode route.
class VoiceCatalogData {
  factory VoiceCatalogData({
    required List<AnimeSource> sources,
    required List<String> preferredSourceOrder,
    required String? libraryId,
    required MediaLanguage? language,
    required MediaLanguage preferredLanguage,
    required String query,
    required WatchProgress? progress,
  }) {
    final byLibrary = <String, List<AnimeSource>>{};
    final seen = <String>{};
    AnimeSource? previous;
    for (final source in sources) {
      if (source.episodes.isEmpty || !seen.add(source.voiceover.id)) continue;
      (byLibrary[source.sourceType] ??= []).add(source);
      if (source.voiceover.id == progress?.voice) previous = source;
    }
    final ids = {
      ...preferredSourceOrder.where(byLibrary.containsKey),
      ...byLibrary.keys,
    };
    // Re-evaluate the saved voice as providers arrive, without overriding a
    // local selection or changing the frequency order of the library buttons.
    final selected = ids.contains(libraryId)
        ? libraryId
        : previous?.sourceType ?? ids.firstOrNull;
    final tracks = byLibrary[selected] ?? const <AnimeSource>[];
    final languages = {
      for (final s in tracks) s.voiceover.translation.audioLanguage,
    };
    final savedLanguage = previous?.sourceType == selected
        ? previous?.voiceover.translation.audioLanguage
        : null;
    final requested = language ?? savedLanguage ?? preferredLanguage;
    final activeLanguage = languages.contains(requested)
        ? requested
        : languages.contains(MediaLanguage.russian)
        ? MediaLanguage.russian
        : languages.contains(MediaLanguage.japanese)
        ? MediaLanguage.japanese
        : languages.firstOrNull ?? requested;
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final choices = <VoiceChoice>[];
    for (final source in tracks) {
      final voice = source.voiceover;
      if (voice.translation.audioLanguage != activeLanguage) continue;
      final brand = VoiceoverBrands.find(
        voice.title,
        source: source.sourceType,
      );
      final title = voice.title.trim().toLowerCase();
      if (words.isNotEmpty) {
        final search = [
          title,
          voice.subtitle,
          voice.translation.label,
          ...voice.participants,
          ...?brand?.aliases,
        ].join(' ').toLowerCase();
        if (!words.every(search.contains)) continue;
      }
      final episode = source == previous ? progress?.episode : null;
      final row = (source: source, title: title, lastEpisode: episode);
      if (episode == null) {
        choices.add(row);
      } else {
        choices.insert(0, row);
      }
    }
    return VoiceCatalogData._(
      sourceCount: seen.length,
      libraries: [
        for (final id in ids)
          (
            id: id,
            name: byLibrary[id]!.first.libraryName.toLowerCase(),
            count: byLibrary[id]!.length,
          ),
      ],
      selectedId: selected,
      languages: languages,
      language: activeLanguage,
      choices: choices,
    );
  }

  const VoiceCatalogData._({
    required this.sourceCount,
    required this.libraries,
    required this.selectedId,
    required this.languages,
    required this.language,
    required this.choices,
  });

  final int sourceCount;
  final List<VoiceLibrary> libraries;
  final String? selectedId;
  final Set<MediaLanguage> languages;
  final MediaLanguage language;
  final List<VoiceChoice> choices;
}
