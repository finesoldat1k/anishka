import 'dart:async';
import 'dart:collection';

import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/repositories/anime_details_repository.dart';
import 'package:anishka/data/services/source_preferences.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:anishka/ui/voices/models/voice_catalog_data.dart';
import 'package:anishka/utils/errors.dart';

class VoiceoverViewModel extends ViewModel {
  VoiceoverViewModel({
    required this._repository,
    required this._sourcePreferences,
    required this._library,
    required this._settings,
    int? animeId,
    AnimeWithSources? anime,
  }) : animeId = animeId ?? anime?.shikimoriAnime.id,
       _anime = anime {
    _expandedLibraries.addAll(
      _savedExpandedLibraries[this.animeId] ?? const {},
    );
    _expandLastPlayedLibrary();
    _sourcePreferences.addListener(_onDependenciesChanged);
    _library.addListener(_onDependenciesChanged);
    _settings.addListener(_onDependenciesChanged);
  }

  static final _expandedByPreferences = Expando<Map<int, Set<String>>>();
  final AnimeDetailsRepository _repository;
  final SourcePreferences _sourcePreferences;
  final LibraryStore _library;
  final PlaybackSettingsStore _settings;
  final int? animeId;
  AnimeWithSources? _anime;
  bool _loading = false;
  String? _error;
  String _query = '';
  MediaLanguage? _language;
  TranslationKind? _kind;
  final Set<String> _expandedLibraries = {};
  Set<String>? _expandedBeforeFilters;
  bool _checkedCurrentLibrary = false;

  AnimeWithSources? get anime => _anime;
  bool get loading => _loading;
  String? get error => _error;
  MediaLanguage? get language => _language;
  TranslationKind? get kind => _kind;
  Set<String> get expandedLibraries => UnmodifiableSetView(_expandedLibraries);
  bool get shouldLoad => _anime == null || !_anime!.hasEpisodes;
  bool get _hasFilters =>
      _language != null || _kind != null || _query.trim().isNotEmpty;

  List<AnimeSource> get _sources {
    final unique = <String, AnimeSource>{};
    for (final source in _anime?.sources ?? <AnimeSource>[]) {
      if (source.episodes.isEmpty) continue;
      unique.putIfAbsent(source.voiceover.id, () => source);
    }
    return unique.values.toList();
  }

  VoiceCatalogData get catalog => VoiceCatalogData(
    sources: _sources,
    preferredSourceOrder: _sourcePreferences.preferredSourceOrder,
    translationPriority: _settings.translationPriority,
    matchesFilters: _matchesFilters,
  );

  Future<void> load({bool refresh = false}) async {
    if (isDisposed) return;
    final id = animeId;
    if (id == null || id <= 0) {
      _error = 'не удалось определить аниме.';
      notifyChanges();
      return;
    }
    final generation = beginRequest();
    _loading = true;
    _error = null;
    notifyChanges();
    try {
      final anime = await _repository.getAnimeWithSources(id, refresh: refresh);
      if (!isCurrentRequest(generation)) return;
      _anime = anime;
      _expandLastPlayedLibrary();
      if (_hasFilters) _expandMatchingLibraries();
    } catch (error) {
      if (isCurrentRequest(generation)) _error = userMessage(error);
    } finally {
      if (isCurrentRequest(generation)) {
        _loading = false;
        notifyChanges();
      }
    }
  }

  void rememberVoice(AnimeSource source) {
    unawaited(
      _sourcePreferences
          .recordSourceSelection(source.sourceType)
          .catchError((Object _) {}),
    );
    final translation = source.voiceover.translation;
    if (translation.audioLanguage != MediaLanguage.unknown) {
      _settings.setAudioLanguage(
        AudioLanguagePreference.forLanguage(translation.audioLanguage),
      );
    }
    if (translation.kind == TranslationKind.subtitles) {
      _settings.setSubtitles(
        SubtitlePreference.forLanguage(translation.subtitleLanguage),
      );
    }
  }

  void setLanguage(MediaLanguage? value) =>
      _updateFilters(() => _language = value);
  void setKind(TranslationKind? value) => _updateFilters(() => _kind = value);
  void setQuery(String value) => _updateFilters(() => _query = value);

  void resetFilters() {
    if (isDisposed) return;
    _language = null;
    _kind = null;
    _query = '';
    _expandedLibraries
      ..clear()
      ..addAll(_expandedBeforeFilters ?? const {});
    _expandedBeforeFilters = null;
    _saveExpandedLibraries();
    notifyChanges();
  }

  void toggleLibrary(String id) {
    if (isDisposed) return;
    final expanded = !_expandedLibraries.remove(id);
    if (expanded) _expandedLibraries.add(id);
    final previous = _expandedBeforeFilters;
    if (_hasFilters && previous != null) {
      if (expanded) {
        previous.add(id);
      } else {
        previous.remove(id);
      }
    }
    _saveExpandedLibraries();
    notifyChanges();
  }

  Map<int, Set<String>> get _savedExpandedLibraries =>
      _expandedByPreferences[_sourcePreferences] ??= {};

  void _saveExpandedLibraries() {
    final id = animeId;
    if (id == null) return;
    _savedExpandedLibraries[id] = Set.of(
      _hasFilters
          ? (_expandedBeforeFilters ?? _expandedLibraries)
          : _expandedLibraries,
    );
    if (_savedExpandedLibraries.length > 48) {
      _savedExpandedLibraries.remove(_savedExpandedLibraries.keys.first);
    }
  }

  void _updateFilters(void Function() update) {
    if (isDisposed) return;
    final hadFilters = _hasFilters;
    update();
    if (!hadFilters && _hasFilters) {
      _expandedBeforeFilters = Set.of(_expandedLibraries);
    }
    if (_hasFilters) {
      _expandMatchingLibraries();
    } else if (hadFilters) {
      _expandedLibraries
        ..clear()
        ..addAll(_expandedBeforeFilters ?? const {});
      _expandedBeforeFilters = null;
    }
    _saveExpandedLibraries();
    notifyChanges();
  }

  void _expandMatchingLibraries() {
    _expandedLibraries
      ..clear()
      ..addAll(
        _sources.where(_matchesFilters).map((source) => source.sourceType),
      );
  }

  bool _matchesFilters(AnimeSource source) {
    final voice = source.voiceover;
    final query = _query.trim().toLowerCase();
    return (_language == null ||
            voice.translation.audioLanguage == _language) &&
        (_kind == null || voice.translation.kind == _kind) &&
        (query.isEmpty ||
            '${voice.title} ${voice.subtitle} ${voice.translation.label}'
                .toLowerCase()
                .contains(query));
  }

  void _expandLastPlayedLibrary() {
    final sources = _sources;
    if (_checkedCurrentLibrary || _anime == null || sources.isEmpty) return;
    _checkedCurrentLibrary = true;
    if (_savedExpandedLibraries.containsKey(animeId)) return;
    for (final source in sources) {
      if (_library.progressFor(source.release.id)?.voice !=
          source.voiceover.id) {
        continue;
      }
      _expandedLibraries.add(source.sourceType);
      _saveExpandedLibraries();
      return;
    }
  }

  void _onDependenciesChanged() {
    _expandLastPlayedLibrary();
    notifyChanges();
  }

  @override
  void dispose() {
    _sourcePreferences.removeListener(_onDependenciesChanged);
    _library.removeListener(_onDependenciesChanged);
    _settings.removeListener(_onDependenciesChanged);
    super.dispose();
  }
}
