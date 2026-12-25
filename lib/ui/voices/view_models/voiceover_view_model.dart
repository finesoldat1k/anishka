import 'dart:async';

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
    _sourceRevision = _sourcePreferences.sourceRevision;
    if (anime?.sourceRevision != null &&
        anime?.sourceRevision != _sourceRevision) {
      _anime = null;
    }
    _sourcePreferences.addListener(_onDependenciesChanged);
    _library.addListener(_onDependenciesChanged);
    _settings.addListener(_onDependenciesChanged);
  }

  final AnimeDetailsRepository _repository;
  final SourcePreferences _sourcePreferences;
  final LibraryStore _library;
  final PlaybackSettingsStore _settings;
  final int? animeId;
  late int _sourceRevision;
  StreamSubscription<AnimeWithSources>? _progress;
  AnimeWithSources? _anime;
  bool _loading = false;
  String? _error;
  List<String> _lookupFailures = const [];
  String _query = '';
  MediaLanguage? _language;
  String? _libraryId;

  AnimeWithSources? get anime => _anime;
  bool get loading => _loading;
  List<String> get failures {
    if (_lookupFailures.isNotEmpty) return _lookupFailures;
    if (_error case final error?) return [error];
    return _anime?.sourceFailures ?? const [];
  }
  bool get shouldLoad =>
      _anime == null ||
      !_anime!.hasEpisodes ||
      _anime!.sourceFailures.isNotEmpty;

  VoiceCatalogData get catalog => VoiceCatalogData(
    sources: _anime?.sources ?? const [],
    preferredSourceOrder: _sourcePreferences.preferredSourceOrder,
    lastEpisode: (source) {
      final progress = _library.progressFor(source.shikimoriAnime.id);
      return progress?.voice == source.voiceover.id ? progress!.episode : null;
    },
    query: _query,
    language: _language ?? _settings.voiceLanguage,
    libraryId: _libraryId,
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
    _lookupFailures = const [];
    notifyChanges();
    unawaited(_progress?.cancel());
    final repository = _repository;
    final keepResults = _anime?.hasEpisodes == true;
    if (repository is AnimeSourcePrefetcher) {
      _progress = (repository as AnimeSourcePrefetcher)
          .sourceProgress(id)
          .listen((partial) {
            if (!isCurrentRequest(generation) ||
                partial.sourceRevision != _sourceRevision) {
              return;
            }
            if (!keepResults) _anime = partial;
            _lookupFailures = partial.sourceFailures;
            notifyChanges();
          });
    }
    try {
      final anime = await _repository.getAnimeWithSources(id, refresh: refresh);
      if (!isCurrentRequest(generation)) return;
      _anime = anime;
      _lookupFailures = const [];
      if (!anime.sources.any((source) => source.sourceType == _libraryId)) {
        _libraryId = null;
      }
    } catch (error) {
      if (isCurrentRequest(generation)) _error = userMessage(error);
    } finally {
      if (isCurrentRequest(generation)) {
        unawaited(_progress?.cancel());
        _progress = null;
        _loading = false;
        notifyChanges();
      }
    }
  }

  void rememberVoice(AnimeSource source) {
    _libraryId = source.sourceType;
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

  void setLanguage(MediaLanguage value) {
    if (isDisposed) return;
    _libraryId ??= catalog.selectedId;
    _language = value;
    notifyChanges();
  }

  void setQuery(String value) {
    if (isDisposed) return;
    // Don't let late results change the library under an active search.
    _libraryId ??= catalog.selectedId;
    _query = value;
    notifyChanges();
  }

  void setLibrary(String id) {
    if (isDisposed) return;
    _libraryId = id;
    notifyChanges();
  }

  void _onDependenciesChanged() {
    if (_sourceRevision != _sourcePreferences.sourceRevision) {
      _sourceRevision = _sourcePreferences.sourceRevision;
      _anime = null;
      unawaited(load());
      return;
    }
    notifyChanges();
  }

  @override
  void dispose() {
    unawaited(_progress?.cancel());
    _sourcePreferences.removeListener(_onDependenciesChanged);
    _library.removeListener(_onDependenciesChanged);
    _settings.removeListener(_onDependenciesChanged);
    super.dispose();
  }
}
