import 'dart:async';

import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/storage/app_config_store.dart';
import 'package:anishka/data/storage/settings_persistence.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AudioLanguagePreference {
  auto('авто', MediaLanguage.unknown),
  russian('русский', MediaLanguage.russian),
  english('английский', MediaLanguage.english),
  japanese('японский', MediaLanguage.japanese);

  const AudioLanguagePreference(this.label, this.language);
  final String label;
  final MediaLanguage language;

  static AudioLanguagePreference fromStorage(Object? value) =>
      values.firstWhere((item) => item.name == value, orElse: () => auto);

  static AudioLanguagePreference forLanguage(MediaLanguage language) => values
      .firstWhere((item) => item.language == language, orElse: () => auto);
}

enum SubtitlePreference {
  auto('авто', MediaLanguage.unknown),
  off('выключены', MediaLanguage.unknown),
  russian('русский', MediaLanguage.russian),
  english('английский', MediaLanguage.english),
  japanese('японский', MediaLanguage.japanese);

  const SubtitlePreference(this.label, this.language);
  final String label;
  final MediaLanguage language;

  static SubtitlePreference fromStorage(Object? value) =>
      values.firstWhere((item) => item.name == value, orElse: () => auto);

  static SubtitlePreference forLanguage(MediaLanguage language) => values
      .firstWhere((item) => item.language == language, orElse: () => auto);
}

/// How libmpv should decode video.
///
/// `auto` lets mpv pick a hardware decoder, `safe` only enables hardware
/// decoding paths that are known to work everywhere, `copy` decodes on the GPU
/// and copies frames back (fixes artefacts from direct rendering), and
/// `software` forces CPU decoding for drivers that crash or produce a
/// green/black picture.
enum VideoDecoderPreset {
  auto('авто', 'mpv сам выбирает аппаратное декодирование', 'auto'),
  safe(
    'совместимость',
    'безопасный аппаратный режим для проблемных драйверов',
    'auto-safe',
  ),
  copy(
    'копирование',
    'аппаратное декодирование с копией кадра — убирает артефакты',
    'auto-copy',
  ),
  software(
    'программное (cpu)',
    'всегда декодирует процессором — максимальная совместимость',
    'no',
  );

  const VideoDecoderPreset(this.label, this.description, this.hwdec);

  final String label;
  final String description;
  final String hwdec;

  bool get hardwareAcceleration => this != software;

  static VideoDecoderPreset fromStorage(Object? value) {
    for (final preset in values) {
      if (preset.name == value) return preset;
    }
    return VideoDecoderPreset.auto;
  }
}

/// Demuxer/network cache size. A larger buffer smooths out unstable HLS
/// sources at the cost of a little extra memory and startup latency.
enum VideoBufferPreset {
  standard('стандартный', '32 мб — обычный просмотр', 32, 10),
  increased('увеличенный', '64 мб — нестабильные hls-потоки', 64, 30),
  maximum(
    'максимальный',
    '128 мб — медленная сеть и частые буферизации',
    128,
    60,
  );

  const VideoBufferPreset(
    this.label,
    this.description,
    this.megabytes,
    this.cacheSeconds,
  );

  final String label;
  final String description;
  final int megabytes;

  /// How many seconds of the stream mpv keeps cached ahead of playback.
  final int cacheSeconds;

  int get bytes => megabytes * 1024 * 1024;

  static VideoBufferPreset fromStorage(Object? value) {
    for (final preset in values) {
      if (preset.name == value) return preset;
    }
    return VideoBufferPreset.standard;
  }
}

/// Which quality the player should prefer when a source offers several.
enum VideoQualityPreference {
  auto('авто', 'максимальное доступное качество', null),
  q1080('1080p', 'полное hd, если источник его отдаёт', '1080'),
  q720('720p', 'баланс чёткости и нагрузки', '720'),
  q480('480p', 'меньше трафика и нагрузки на слабых устройствах', '480');

  const VideoQualityPreference(this.label, this.description, this.quality);

  final String label;
  final String description;
  final String? quality;

  static VideoQualityPreference fromStorage(Object? value) {
    for (final preset in values) {
      if (preset.name == value) return preset;
    }
    return VideoQualityPreference.auto;
  }

  /// Match a source quality label such as `720` to its preset.
  static VideoQualityPreference? fromQuality(String quality) {
    for (final preset in values) {
      if (preset.quality == quality) return preset;
    }
    return null;
  }
}

/// Persisted playback preferences shared by the settings screen and player.
class PlaybackSettingsStore extends ChangeNotifier {
  PlaybackSettingsStore(SharedPreferences prefs, {this.config})
    : _prefs = SettingsPersistence(prefs, config) {
    _load();
    config?.addListener(_onConfigChanged);
  }

  static const _decoderKey = 'anishka.playback.decoder.v1';
  static const _bufferKey = 'anishka.playback.buffer.v1';
  static const _qualityKey = 'anishka.playback.quality.v1';
  static const _volumeKey = 'anishka.playback.volume.v1';
  static const _skipKey = 'anishka.playback.skip.seconds.v1';
  static const _autoNextEpisodeKey = 'anishka.playback.auto.next.episode.v1';
  static const _episodeActionLeadKey =
      'anishka.playback.episode.action.lead.seconds.v1';
  static const _audioLanguageKey = 'anishka.playback.audio.language.v1';
  static const _voiceLanguageKey = 'anishka.playback.voice.language.v1';
  static const _subtitleKey = 'anishka.playback.subtitles.v1';

  final SettingsPersistence _prefs;
  final AppConfigStore? config;
  int _configRevision = 0;

  void _onConfigChanged() {
    if (_configRevision == config!.revision) return;
    _configRevision = config!.revision;
    _load();
    notifyListeners();
  }

  @override
  void dispose() {
    config?.removeListener(_onConfigChanged);
    super.dispose();
  }

  VideoDecoderPreset _decoder = VideoDecoderPreset.auto;
  VideoBufferPreset _buffer = VideoBufferPreset.standard;
  VideoQualityPreference _quality = VideoQualityPreference.auto;
  double _volume = 100;
  int _skipSeconds = 90;
  bool _autoNextEpisode = false;
  int _episodeActionLeadSeconds = 120;
  AudioLanguagePreference _audioLanguage = AudioLanguagePreference.auto;
  MediaLanguage _voiceLanguage = MediaLanguage.russian;
  SubtitlePreference _subtitles = SubtitlePreference.auto;

  VideoDecoderPreset get decoder => _decoder;
  VideoBufferPreset get buffer => _buffer;
  VideoQualityPreference get quality => _quality;
  double get volume => _volume;
  int get skipSeconds => _skipSeconds;
  Duration get skipDuration => Duration(seconds: _skipSeconds);
  bool get autoNextEpisode => _autoNextEpisode;
  int get episodeActionLeadSeconds => _episodeActionLeadSeconds;
  Duration get episodeActionLeadDuration =>
      Duration(seconds: _episodeActionLeadSeconds);
  AudioLanguagePreference get audioLanguage => _audioLanguage;

  /// Initial picker language is independent of track changes inside the player.
  MediaLanguage get voiceLanguage => _voiceLanguage;
  SubtitlePreference get subtitles => _subtitles;
  bool get isVideoDefault =>
      _decoder == VideoDecoderPreset.auto &&
      _buffer == VideoBufferPreset.standard &&
      _quality == VideoQualityPreference.auto;
  bool get isAudioDefault =>
      _volume == 100 &&
      _audioLanguage == AudioLanguagePreference.auto &&
      _voiceLanguage == MediaLanguage.russian;
  bool get isSubtitlesDefault => _subtitles == SubtitlePreference.auto;
  bool get isPlaybackDefault =>
      _skipSeconds == 90 &&
      !_autoNextEpisode &&
      _episodeActionLeadSeconds == 120;

  Map<String, Object?> toBackupJson() => {
    'decoder': _decoder.name,
    'buffer': _buffer.name,
    'quality': _quality.name,
    'volume': _volume,
    'skipSeconds': _skipSeconds,
    'autoNextEpisode': _autoNextEpisode,
    'episodeActionLeadSeconds': _episodeActionLeadSeconds,
    'audioLanguage': _audioLanguage.name,
    'voiceLanguage': _voiceLanguage.name,
    'subtitles': _subtitles.name,
  };

  void restoreBackup(Map<String, dynamic> settings) {
    // Backup fields are scalar values; copy before setters notify listeners.
    final snapshot = Map<String, dynamic>.unmodifiable(settings);
    setDecoder(
      VideoDecoderPreset.values.firstWhere(
        (value) => value.name == snapshot['decoder'],
      ),
    );
    setBuffer(
      VideoBufferPreset.values.firstWhere(
        (value) => value.name == snapshot['buffer'],
      ),
    );
    setQuality(
      VideoQualityPreference.values.firstWhere(
        (value) => value.name == snapshot['quality'],
      ),
    );
    setVolume((snapshot['volume'] as num).toDouble());
    setSkipSeconds(snapshot['skipSeconds'] as int);
    setAutoNextEpisode(snapshot['autoNextEpisode'] as bool);
    setEpisodeActionLeadSeconds(snapshot['episodeActionLeadSeconds'] as int);
    setVoiceLanguage(_readVoiceLanguage(snapshot['voiceLanguage']));
    setAudioLanguage(
      AudioLanguagePreference.values.firstWhere(
        (value) => value.name == snapshot['audioLanguage'],
      ),
    );
    setSubtitles(
      SubtitlePreference.values.firstWhere(
        (value) => value.name == snapshot['subtitles'],
      ),
    );
  }

  int get bufferBytes => _buffer.bytes;
  int get cacheSeconds => _buffer.cacheSeconds;
  bool get hardwareAcceleration => _decoder.hardwareAcceleration;
  String get hwdec => _decoder.hwdec;

  void _load() {
    _voiceLanguage = _readVoiceLanguage(_prefs.get(_voiceLanguageKey));
    _audioLanguage = AudioLanguagePreference.fromStorage(
      _prefs.get(_audioLanguageKey),
    );
    _subtitles = SubtitlePreference.fromStorage(_prefs.get(_subtitleKey));
    _decoder = VideoDecoderPreset.fromStorage(_prefs.getString(_decoderKey));
    _buffer = VideoBufferPreset.fromStorage(_prefs.getString(_bufferKey));
    _quality = VideoQualityPreference.fromStorage(
      _prefs.getString(_qualityKey),
    );
    final savedVolume = _prefs.get(_volumeKey);
    if (savedVolume is num && savedVolume.isFinite) {
      _volume = savedVolume.toDouble().clamp(0, 100);
    }
    final savedSkip = _prefs.get(_skipKey);
    if (savedSkip is int) _skipSeconds = savedSkip.clamp(1, 600);
    final savedAutoNext = _prefs.getBool(_autoNextEpisodeKey);
    if (savedAutoNext != null) _autoNextEpisode = savedAutoNext;
    final savedActionLead = _prefs.get(_episodeActionLeadKey);
    if (savedActionLead is int) {
      _episodeActionLeadSeconds = savedActionLead == 120 ? 120 : 0;
    }
  }

  void setVolume(double value) {
    if (!value.isFinite) return;
    final next = value.clamp(0.0, 100.0);
    if (_volume == next) return;
    _volume = next;
    unawaited(_prefs.setDouble(_volumeKey, next));
    notifyListeners();
  }

  void setSkipSeconds(int value) {
    final next = value.clamp(1, 600);
    if (_skipSeconds == next) return;
    _skipSeconds = next;
    unawaited(_prefs.setInt(_skipKey, next));
    notifyListeners();
  }

  void setAutoNextEpisode(bool value) {
    if (_autoNextEpisode == value) return;
    _autoNextEpisode = value;
    unawaited(_prefs.setBool(_autoNextEpisodeKey, value));
    notifyListeners();
  }

  void setEpisodeActionLeadSeconds(int value) {
    final next = value >= 120 ? 120 : 0;
    if (_episodeActionLeadSeconds == next) return;
    _episodeActionLeadSeconds = next;
    unawaited(_prefs.setInt(_episodeActionLeadKey, next));
    notifyListeners();
  }

  void setDecoder(VideoDecoderPreset value) {
    if (_decoder == value) return;
    _decoder = value;
    unawaited(_prefs.setString(_decoderKey, value.name));
    notifyListeners();
  }

  void setBuffer(VideoBufferPreset value) {
    if (_buffer == value) return;
    _buffer = value;
    unawaited(_prefs.setString(_bufferKey, value.name));
    notifyListeners();
  }

  void setQuality(VideoQualityPreference value) {
    if (_quality == value) return;
    _quality = value;
    unawaited(_prefs.setString(_qualityKey, value.name));
    notifyListeners();
  }

  void setAudioLanguage(AudioLanguagePreference value) {
    if (_audioLanguage == value) return;
    _audioLanguage = value;
    unawaited(_prefs.setString(_audioLanguageKey, value.name));
    notifyListeners();
  }

  MediaLanguage _readVoiceLanguage(Object? value) =>
      value == 'japanese' ? MediaLanguage.japanese : MediaLanguage.russian;

  void setVoiceLanguage(MediaLanguage value) {
    if (value != MediaLanguage.russian && value != MediaLanguage.japanese) {
      return;
    }
    if (_voiceLanguage == value) return;
    _voiceLanguage = value;
    unawaited(_prefs.setString(_voiceLanguageKey, value.name));
    notifyListeners();
  }

  void setSubtitles(SubtitlePreference value) {
    if (_subtitles == value) return;
    _subtitles = value;
    unawaited(_prefs.setString(_subtitleKey, value.name));
    notifyListeners();
  }

  /// Prefer matching translations without hiding alternatives when unavailable.
  int translationPriority(TranslationInfo translation) {
    final audio =
        _audioLanguage == AudioLanguagePreference.auto ||
            _audioLanguage.language == translation.audioLanguage
        ? 0
        : 10;
    final subtitles = switch (_subtitles) {
      SubtitlePreference.auto => 0,
      SubtitlePreference.off =>
        translation.kind == TranslationKind.subtitles ? 1 : 0,
      _ => translation.subtitleLanguage == _subtitles.language ? 0 : 1,
    };
    return audio + subtitles;
  }

  /// Pick the preferred quality from the options offered by an episode.
  ///
  /// `auto` keeps the source order (highest first). An explicit preference
  /// falls back to the closest lower option and then to the highest available,
  /// so a 1080p preference still plays a 720p-only source.
  String preferredQuality(List<String> options) {
    if (options.isEmpty) return '';
    final wanted = _quality.quality;
    if (wanted == null) return options.first;
    if (options.contains(wanted)) return wanted;

    final wantedValue = int.tryParse(wanted) ?? 0;
    final sorted = [...options]
      ..sort((a, b) => (int.tryParse(b) ?? 0).compareTo(int.tryParse(a) ?? 0));
    for (final option in sorted) {
      final value = int.tryParse(option) ?? 0;
      if (value <= wantedValue) return option;
    }
    return sorted.last;
  }

  void resetVideo() {
    setDecoder(VideoDecoderPreset.auto);
    setBuffer(VideoBufferPreset.standard);
    setQuality(VideoQualityPreference.auto);
  }

  void resetAudio() {
    setVolume(100);
    setVoiceLanguage(MediaLanguage.russian);
    setAudioLanguage(AudioLanguagePreference.auto);
  }

  void resetSubtitles() => setSubtitles(SubtitlePreference.auto);

  void resetPlayback() {
    setSkipSeconds(90);
    setAutoNextEpisode(false);
    setEpisodeActionLeadSeconds(120);
  }

  void reset() {
    _decoder = VideoDecoderPreset.auto;
    _buffer = VideoBufferPreset.standard;
    _quality = VideoQualityPreference.auto;
    _volume = 100;
    _skipSeconds = 90;
    _autoNextEpisode = false;
    _episodeActionLeadSeconds = 120;
    _audioLanguage = AudioLanguagePreference.auto;
    _voiceLanguage = MediaLanguage.russian;
    _subtitles = SubtitlePreference.auto;
    unawaited(_prefs.remove(_decoderKey));
    unawaited(_prefs.remove(_bufferKey));
    unawaited(_prefs.remove(_qualityKey));
    unawaited(_prefs.remove(_volumeKey));
    unawaited(_prefs.remove(_skipKey));
    unawaited(_prefs.remove(_autoNextEpisodeKey));
    unawaited(_prefs.remove(_episodeActionLeadKey));
    unawaited(_prefs.remove(_audioLanguageKey));
    unawaited(_prefs.remove(_voiceLanguageKey));
    unawaited(_prefs.remove(_subtitleKey));
    notifyListeners();
  }
}
