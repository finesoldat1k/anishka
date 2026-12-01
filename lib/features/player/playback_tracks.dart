import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import '../../core/models/translation.dart';
import '../../core/storage/playback_settings_store.dart';
import 'subtitle_format.dart';

bool isMediaTrack(String id) => id != 'auto' && id != 'no';

String mediaTrackLabel(String? title, String? language, String fallback) {
  final name = title?.trim() ?? '';
  final parsed = MediaLanguage.parse(language);
  final label = parsed == MediaLanguage.unknown
      ? language?.trim() ?? ''
      : parsed.label;
  final parts = [if (name.isNotEmpty) name, if (label.isNotEmpty) label];
  return parts.isEmpty ? fallback : parts.join(' · ');
}

AudioTrack? preferredAudioTrack(
  List<AudioTrack> tracks,
  MediaLanguage language,
) => tracks
    .where((track) => MediaLanguage.parse(track.language) == language)
    .firstOrNull;

SubtitleTrack preferredSubtitleTrack(
  List<SubtitleTrack> tracks,
  SubtitlePreference preference, {
  MediaLanguage sourceLanguage = MediaLanguage.unknown,
}) {
  if (preference == SubtitlePreference.off || tracks.isEmpty) {
    return SubtitleTrack.no();
  }
  final language = preference == SubtitlePreference.auto
      ? sourceLanguage
      : preference.language;
  final match = tracks
      .where(
        (track) =>
            language != MediaLanguage.unknown &&
            MediaLanguage.parse(track.language) == language,
      )
      .firstOrNull;
  return match ??
      (preference == SubtitlePreference.auto
          ? tracks.first
          : SubtitleTrack.no());
}

/// Keeps real stream tracks and source-supplied subtitle files in one menu.
/// A generation check prevents an old subtitle download affecting a new episode.
class PlaybackTracksController extends ChangeNotifier {
  PlaybackTracksController(this.player, this.settings) {
    _subscriptions.add(
      player.stream.tracks.listen((_) {
        if (!_active) return;
        notifyListeners();
        _scheduleApply();
      }),
    );
    _subscriptions.add(
      player.stream.track.listen((_) {
        if (_active) notifyListeners();
      }),
    );
    settings.addListener(_preferencesChanged);
  }

  final Player player;
  final PlaybackSettingsStore settings;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  TranslationInfo translation = const TranslationInfo();
  List<SubtitleSource> _external = const [];
  bool _active = false;
  bool _disposed = false;
  bool _applying = false;
  bool _pending = false;
  int _generation = 0;
  AudioTrack? _manualAudio;
  SubtitleTrack? _manualSubtitle;
  AudioTrack? _appliedAudio;
  SubtitleTrack? _appliedSubtitle;
  String? error;
  AudioLanguagePreference? _lastAudioPreference;
  SubtitlePreference? _lastSubtitlePreference;

  List<AudioTrack> get audioTracks => !_active
      ? const []
      : player.state.tracks.audio
            .where((track) => isMediaTrack(track.id))
            .toList();

  List<SubtitleTrack> get subtitleTracks {
    if (!_active) return const [];
    final externalTitles = _external.map((track) => track.title).toSet();
    return [
      ...player.state.tracks.subtitle.where(
        (track) =>
            isMediaTrack(track.id) && !externalTitles.contains(track.title),
      ),
      for (final track in _external)
        SubtitleTrack.uri(
          track.url,
          title: track.title,
          language: track.language.code,
        ),
    ];
  }

  AudioTrack get selectedAudio => _appliedAudio ?? player.state.track.audio;
  SubtitleTrack get selectedSubtitle => _appliedSubtitle ?? SubtitleTrack.no();

  void prepare(TranslationInfo info, List<SubtitleSource> external) {
    _generation++;
    _active = false;
    translation = info;
    _external = {for (final track in external) track.url: track}.values
        .toList();
    _manualAudio = null;
    _manualSubtitle = null;
    _appliedAudio = null;
    _appliedSubtitle = null;
    error = null;
  }

  void suspend() {
    _active = false;
    _generation++;
  }

  void activate() {
    if (_disposed) return;
    _active = true;
    _lastAudioPreference = settings.audioLanguage;
    _lastSubtitlePreference = settings.subtitles;
    notifyListeners();
    _scheduleApply();
  }

  void _preferencesChanged() {
    if (_lastAudioPreference == settings.audioLanguage &&
        _lastSubtitlePreference == settings.subtitles) {
      return;
    }
    if (_lastAudioPreference != settings.audioLanguage) _manualAudio = null;
    if (_lastSubtitlePreference != settings.subtitles) _manualSubtitle = null;
    _lastAudioPreference = settings.audioLanguage;
    _lastSubtitlePreference = settings.subtitles;
    _scheduleApply();
  }

  void selectAudio(AudioTrack track) {
    _manualAudio = track;
    _lastAudioPreference = AudioLanguagePreference.forLanguage(
      MediaLanguage.parse(track.language),
    );
    settings.setAudioLanguage(_lastAudioPreference!);
    _scheduleApply();
  }

  void selectSubtitle(SubtitleTrack track) {
    _manualSubtitle = track;
    _lastSubtitlePreference = track.id == 'no'
        ? SubtitlePreference.off
        : SubtitlePreference.forLanguage(MediaLanguage.parse(track.language));
    settings.setSubtitles(_lastSubtitlePreference!);
    _scheduleApply();
  }

  void _scheduleApply() {
    if (!_active || _disposed) return;
    _pending = true;
    if (!_applying) unawaited(_apply());
  }

  Future<void> _apply() async {
    _applying = true;
    var generation = _generation;
    try {
      while (_pending && _active && !_disposed) {
        _pending = false;
        generation = _generation;
        final language = settings.audioLanguage == AudioLanguagePreference.auto
            ? translation.audioLanguage
            : settings.audioLanguage.language;
        final audio =
            _manualAudio ?? preferredAudioTrack(audioTracks, language);
        if (audio != null && audio != _appliedAudio) {
          await player.setAudioTrack(audio);
          if (_disposed || generation != _generation) continue;
          _appliedAudio = audio;
        }
        final subtitle =
            _manualSubtitle ??
            preferredSubtitleTrack(
              subtitleTracks,
              settings.subtitles,
              sourceLanguage: translation.subtitleLanguage,
            );
        if (subtitle == _appliedSubtitle) continue;
        var playable = subtitle;
        final external = _external
            .where((track) => track.url == subtitle.id)
            .firstOrNull;
        if (external != null) {
          final response = await _dio.get<String>(
            external.url,
            options: Options(
              responseType: ResponseType.plain,
              headers: external.headers,
            ),
          );
          if (_disposed || generation != _generation || _pending) continue;
          final data = response.data ?? '';
          if (data.trim().isEmpty) {
            throw const FormatException('Empty subtitles');
          }
          playable = SubtitleTrack.data(
            kIsWeb ? subtitleToWebVtt(data) : data,
            title: subtitle.title,
            language: subtitle.language,
          );
        }
        if (_disposed || generation != _generation) continue;
        await player.setSubtitleTrack(playable);
        if (_disposed || generation != _generation) continue;
        _appliedSubtitle = subtitle;
        error = null;
        notifyListeners();
      }
    } catch (_) {
      if (!_disposed && _active && generation == _generation) {
        error = 'не удалось применить дорожку. попробуйте выбрать её ещё раз.';
        notifyListeners();
      }
    } finally {
      _applying = false;
      if (_pending && _active && !_disposed) _scheduleApply();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    settings.removeListener(_preferencesChanged);
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _dio.close(force: true);
    super.dispose();
  }
}
