import 'dart:async';

import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/repositories/anime_playback_repository.dart';
import 'package:anishka/data/services/playback/frame_extractor.dart';
import 'package:anishka/data/services/playback/frame_preview_stream.dart';
import 'package:anishka/data/services/playback/playback_stream_cache.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:anishka/ui/player/models/player_seek_feedback_data.dart';
import 'package:anishka/ui/player/view_models/frame_preview_controller.dart';
import 'package:anishka/ui/player/view_models/playback_recovery.dart';
import 'package:anishka/ui/player/view_models/playback_tracks_controller.dart';
import 'package:anishka/ui/player/view_models/player_controls_controller.dart';
import 'package:anishka/ui/player/view_models/player_seek_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Owns playback, subscriptions and request lifetimes without a BuildContext.
class PlayerViewModel extends ViewModel {
  PlayerViewModel({
    required this._repository,
    required this._library,
    required PlaybackSettingsStore settings,
    required this.releaseId,
    required this.episodeOrdinal,
    required this._embedSupported,
    this.source,
  }) : _playbackSettings = settings {
    _seek = PlayerSeekController(
      onSeek: _performSeek,
      onInteraction: revealControls,
      onGestureStart: () => _controls.cancelHide(),
      canSeek: () => _player != null,
      totalDuration: () => _totalDuration,
    );
    _volume = settings.volume;
    if (_volume > 0) _lastVolume = _volume;
    settings.addListener(_syncPlaybackPreferences);
    _recovery = PlaybackRecovery(
      onRetry: () => _episode == null ? load(refresh: true) : _retryPlayback(),
      onChanged: () {
        if (!_active || _leaving) return;
        final controlsAlreadyVisible = _controls.visible;
        _controls.show();
        if (controlsAlreadyVisible) _updateState(() {});
      },
    );
    _controls = PlayerControlsController(
      onChanged: () => _updateState(() {}),
      playbackAllowsHide: _playbackAllowsControlsHide,
    );
  }

  final int releaseId;
  int get _progressId =>
      source?.shikimoriAnime.id ?? _release?.libraryId ?? releaseId;
  Set<int> get watchedEpisodes =>
      _library.progressFor(_progressId)?.watchedEpisodes ?? const {};
  final int episodeOrdinal;
  final AnimeSource? source;
  final bool _embedSupported;
  int _focusRequest = 0;
  bool get _active => !isDisposed;
  int get focusRequest => _focusRequest;

  final AnimePlaybackRepository _repository;
  final LibraryStore _library;
  final PlaybackSettingsStore _playbackSettings;

  Player? _player;
  VideoController? _controller;
  PlaybackTracksController? _tracks;
  final _subscriptions = <StreamSubscription<dynamic>>[];

  AnimeRelease? _release;
  AnimeEpisode? _episode;
  VoiceoverInfo? _voice;

  bool _loadingRelease = true;
  late final PlaybackRecovery _recovery;
  final _checkpoint = PlaybackCheckpoint();
  bool _acceptPlayerEvents = false;
  bool _shouldPlay = true;
  bool _openingStream = false;
  bool _backgrounded = false;
  bool _leaving = false;

  bool _playing = false;
  bool _buffering = true;
  bool _completed = false;

  String _quality = '1080';
  final _streams = PlaybackStreamCache();
  FramePreviewController? _preview;

  bool _embedFallback = false;
  double _volume = 100;
  double _lastVolume = 80;
  double _rate = 1;

  /// Incremented whenever a new playback request starts. Async completions
  /// from older requests are ignored, so quickly switching episodes or
  /// qualities can never overwrite the newest selection.
  int _playbackToken = 0;

  // A new drag can start while a previous timeline seek is still pending.
  int _seekInteractionToken = 0;
  late final PlayerSeekController _seek;
  late final PlayerControlsController _controls;
  ValueNotifier<Duration> get _position => _seek.position;
  ValueNotifier<Duration> get _duration => _seek.duration;
  ValueNotifier<Duration> get _buffer => _seek.buffer;
  ValueNotifier<Duration?> get _dragPosition => _seek.dragPosition;
  ValueNotifier<PlayerSeekFeedbackData?> get _seekFeedback => _seek.feedback;
  int _lastSavedPositionSecond = -1;

  /// What the quality pill should show.
  ///
  /// `auto` is a persistent playback mode, not a stream label: when it is
  /// selected the player must say «авто» even if the best stream happens to be
  /// 1080p, so the top bar and the settings sheet stay in sync.
  String get _displayQuality {
    if (_isEmbedPlayback) return _quality;
    return _playbackSettings.quality == VideoQualityPreference.auto
        ? 'auto'
        : _quality;
  }

  Duration get _totalDuration {
    final known = _duration.value;
    if (known > Duration.zero) return known;
    return _episode?.duration ?? Duration.zero;
  }

  List<AnimeEpisode> get _playableEpisodes =>
      _release?.episodes.where((episode) => episode.hasStream).toList() ??
      const [];

  /// Whether the completion of an async playback step still belongs to the
  /// latest request.
  bool _isCurrentPlayback(int token) =>
      _active && !_leaving && token == _playbackToken;

  /// Whether this platform can render the provider player in-app.
  bool canEmbed(AnimeEpisode episode) =>
      _embedSupported && episode.embedUrl?.trim().isNotEmpty == true;

  /// Providers that expose only an embed player cannot be fed to media_kit.
  ///
  /// On web the iframe is the primary path (these players send no CORS
  /// headers). On native platforms a direct resolver is tried first; the
  /// embed is used when no resolver exists or resolution fails.
  bool _preferEmbed(AnimeEpisode episode) {
    if (episode.streamUrl != null) return false;
    if (!canEmbed(episode)) return false;
    if (kIsWeb) return true;
    return !episode.canResolve;
  }

  bool get _isEmbedPlayback =>
      _embedFallback &&
      _embedSupported &&
      _episode?.embedUrl?.trim().isNotEmpty == true;

  bool _isCurrentEpisode(AnimeEpisode episode) =>
      episode.id == _episode?.id && episode.ordinal == _episode?.ordinal;

  AnimeEpisode? get _previousEpisode {
    final items = _playableEpisodes;
    final index = items.indexWhere(_isCurrentEpisode);
    if (index <= 0) return null;
    return items[index - 1];
  }

  AnimeEpisode? get _nextEpisode {
    final items = _playableEpisodes;
    final index = items.indexWhere(_isCurrentEpisode);
    if (index < 0 || index >= items.length - 1) return null;
    return items[index + 1];
  }

  AnimeRelease? get release => _release;
  AnimeEpisode? get episode => _episode;
  VoiceoverInfo? get voice => _voice;
  VideoController? get controller => _controller;
  PlaybackTracksController? get tracks => _tracks;
  FramePreviewController? get preview => _preview;
  bool get loadingRelease => _loadingRelease;
  bool get playing => _playing;
  bool get buffering => _buffering;
  bool get completed => _completed;
  bool get openingStream => _openingStream;
  bool get shouldPlay => _shouldPlay;
  bool get controlsVisible => _controls.visible;
  bool get leaving => _leaving;
  bool get menuOpen => _controls.menuOpen;
  bool get recovering => _recovery.recovering;
  double get volume => _volume;
  double get rate => _rate;
  String get displayQuality => _displayQuality;
  bool get isEmbedPlayback => _isEmbedPlayback;
  AnimeEpisode? get previousEpisode => _previousEpisode;
  AnimeEpisode? get nextEpisode => _nextEpisode;
  ValueListenable<Duration> get position => _position;
  ValueListenable<Duration> get duration => _duration;
  ValueListenable<Duration> get buffer => _buffer;
  ValueListenable<Duration?> get dragPosition => _dragPosition;
  ValueListenable<PlayerSeekFeedbackData?> get seekFeedback => _seekFeedback;

  void _updateState(void Function() change) {
    if (isDisposed) return;
    change();
    notifyChanges();
  }

  void openMenu() {
    _controls.openMenu();
  }

  void closeMenu() {
    _controls.closeMenu();
  }

  void setControlsFocused(bool focused) {
    _controls.setFocused(focused);
  }

  void setSeekBarHovered(bool hovered) {
    _controls.setSeekBarHovered(hovered);
  }

  void startTimelineSeek() {
    _seekInteractionToken++;
    _controls.cancelHide();
  }

  void updateTimelineSeek(Duration position) => _dragPosition.value = position;
  Future<void> endTimelineSeek(Duration position) async {
    final token = _playbackToken;
    final interactionToken = ++_seekInteractionToken;
    await seekTo(position);
    if (!_isCurrentPlayback(token) ||
        interactionToken != _seekInteractionToken) {
      return;
    }
    _dragPosition.value = null;
    revealControls();
  }

  void pauseForBackground() {
    _backgrounded = true;
    if (!kIsWeb && !_openingStream && !_recovery.recovering) {
      _shouldPlay = false;
    }
    _recovery.suspend();
  }

  void resumeFromBackground() {
    if (!_backgrounded) return;
    _backgrounded = false;
    _recovery.resume();
    _recovery.watchForProgress(
      expected:
          _shouldPlay && !_completed && !_isEmbedPlayback && !_loadingRelease,
    );
  }

  Future<void> load({bool refresh = false}) async {
    final token = ++_playbackToken;
    _updateState(() {
      _loadingRelease = true;
    });

    try {
      var provided = source;
      if (provided != null && refresh) {
        provided =
            await _repository.refreshPlaybackSource(provided) ?? provided;
        if (!_isCurrentPlayback(token)) return;
      }
      if (provided != null) {
        final release = provided.release;
        final voice = provided.voiceover;
        if (!_isCurrentPlayback(token)) return;
        _library.syncSnapshot(
          release.copyWith(shikimoriId: provided.shikimoriAnime.id),
        );

        AnimeEpisode? episode;
        for (final item in release.episodes) {
          if (item.ordinal == episodeOrdinal && item.hasStream) {
            episode = item;
            break;
          }
        }
        episode ??= _firstPlayable(release);
        if (episode == null) {
          _updateState(() {
            _release = release;
          });
          _recovery.schedule();
          return;
        }

        final qualities = _qualityOptions(episode);
        final quality = _playbackSettings.preferredQuality(qualities);
        _updateState(() {
          _release = release;
          _episode = episode;
          _voice = voice;
          _quality = quality.isEmpty ? 'auto' : quality;
          _loadingRelease = false;
        });
        final saved = _library.progressFor(_progressId);
        final resumePosition =
            saved != null &&
                saved.episode == episode.ordinal &&
                saved.voice == voice.id
            ? Duration(milliseconds: (saved.positionSeconds * 1000).round())
            : Duration.zero;
        await _startPlayback(
          episode,
          voice,
          position: resumePosition,
          retry: refresh,
        );
        return;
      }

      final release = await _repository.release(releaseId, refresh: refresh);
      if (!_isCurrentPlayback(token)) return;
      _library.syncSnapshot(release);

      AnimeEpisode? episode;
      for (final item in release.episodes) {
        if (item.ordinal == episodeOrdinal && item.hasStream) {
          episode = item;
          break;
        }
      }
      if (episode == null) {
        for (final item in release.episodes) {
          if (item.hasStream) {
            episode = item;
            break;
          }
        }
      }

      if (episode == null) {
        _updateState(() {
          _release = release;
        });
        _recovery.schedule();
        return;
      }

      final voice = AniLibriaVoiceover(
        releaseId: release.id,
        members: release.members,
        episodes: release.episodes.length,
      );
      final qualities = _qualityOptions(episode);
      final quality = _playbackSettings.preferredQuality(qualities);

      _updateState(() {
        _release = release;
        _episode = episode;
        _voice = voice;
        _quality = quality.isEmpty ? 'auto' : quality;
        _loadingRelease = false;
      });

      final saved = _library.progressFor(_progressId);
      final resumePosition =
          saved != null &&
              saved.episode == episode.ordinal &&
              saved.voice == voice.id
          ? Duration(milliseconds: (saved.positionSeconds * 1000).round())
          : Duration.zero;
      await _startPlayback(
        episode,
        voice,
        position: resumePosition,
        retry: refresh,
      );
    } catch (error) {
      if (!_isCurrentPlayback(token)) return;
      _recoverPlayback(error);
    }
  }

  Player _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;

    final player = Player(
      configuration: PlayerConfiguration(
        title: 'анишка',
        bufferSize: _playbackSettings.bufferBytes,
      ),
    );
    _player = player;
    _tracks = PlaybackTracksController(player, _playbackSettings);
    _controller = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        hwdec: _playbackSettings.hwdec,
        enableHardwareAcceleration: _playbackSettings.hardwareAcceleration,
      ),
    );
    _listenTo(player);
    unawaited(applyPlaybackProperties(player));
    return player;
  }

  Future<void> applyPlaybackProperties([Player? target]) async {
    final player = target ?? _player;
    if (player == null || kIsWeb) return;

    final buffer = _playbackSettings.bufferBytes;
    final properties = <String, String>{
      'hwdec': _playbackSettings.hwdec,
      'cache': 'yes',
      'cache-secs': '${_playbackSettings.cacheSeconds}',
      'demuxer-readahead-secs': '${_playbackSettings.cacheSeconds}',
      'demuxer-max-bytes': '$buffer',
      'demuxer-max-back-bytes': '${buffer ~/ 2}',
    };
    try {
      // `setProperty` exists on the native player only. Using `dynamic` keeps
      // the web build free of the FFI-only class while `kIsWeb` guards the
      // call at runtime.
      final dynamic native = player.platform;
      for (final entry in properties.entries) {
        try {
          await native.setProperty(entry.key, entry.value);
        } catch (_) {
          // Unknown option on this platform — keep applying the rest.
        }
      }
    } catch (_) {
      // A platform without native mpv properties must not break playback.
    }
  }

  void _listenTo(Player player) {
    final stream = player.stream;

    _subscriptions.add(
      stream.position.listen((value) {
        if (!_active || !_acceptPlayerEvents) return;
        final previous = _checkpoint.position;
        if (!_checkpoint.update(value)) return;
        if (_dragPosition.value == null) _position.value = value;
        if ((value.inSeconds - _lastSavedPositionSecond).abs() >= 5) {
          _saveCurrentProgress(position: value);
          _lastSavedPositionSecond = value.inSeconds;
        }
        if (value > previous && _shouldPlay) {
          final wasRecovering = _recovery.recovering;
          _recovery.progressed();
          _recovery.watchForProgress(expected: true);
          if (_openingStream || _buffering) {
            _updateState(() {
              _openingStream = false;
              _buffering = false;
            });
            _controls.scheduleHide();
          } else if (wasRecovering) {
            _controls.scheduleHide();
          }
        }
      }),
    );

    _subscriptions.add(
      stream.duration.listen((value) {
        if (!_active || !_acceptPlayerEvents || value <= Duration.zero) return;
        _duration.value = value;
        if (!_shouldPlay) {
          _recovery.progressed();
          _updateState(() {
            _openingStream = false;
            _buffering = false;
          });
        }
      }),
    );

    _subscriptions.add(
      stream.buffer.listen((value) {
        if (!_active || !_acceptPlayerEvents) return;
        _buffer.value = value;
      }),
    );

    _subscriptions.add(
      stream.playing.listen((value) {
        if (!_active || !_acceptPlayerEvents) return;
        _updateState(() {
          _playing = value;
        });
        if (value) {
          _controls.scheduleHide();
        } else {
          _controls.show();
        }
      }),
    );

    _subscriptions.add(
      stream.buffering.listen((value) {
        if (!_active || !_acceptPlayerEvents) return;
        _updateState(() => _buffering = value);
      }),
    );

    _subscriptions.add(
      stream.completed.listen((value) {
        if (!_active || !_acceptPlayerEvents) return;
        if (value &&
            _totalDuration > Duration.zero &&
            _checkpoint.position + const Duration(seconds: 3) <
                _totalDuration) {
          _recoverPlayback('stream ended before the episode finished');
          return;
        }
        final shouldAutoPlayNext =
            value && !_completed && _playbackSettings.autoNextEpisode;
        _updateState(() {
          _completed = value;
        });
        if (value) {
          _saveCurrentProgress(position: _checkpoint.position);
          _shouldPlay = false;
          _recovery.reset();
          _controls.show();
          if (shouldAutoPlayNext && _nextEpisode != null) {
            unawaited(playEpisode(_nextEpisode!));
          }
        }
      }),
    );

    _subscriptions.add(
      stream.volume.listen((value) {
        if (!_active || !_acceptPlayerEvents) return;
        _updateState(() => _volume = value);
      }),
    );

    _subscriptions.add(
      stream.rate.listen((value) {
        if (!_active || !_acceptPlayerEvents) return;
        _updateState(() => _rate = value);
      }),
    );

    _subscriptions.add(
      stream.error.listen((value) {
        if (!_active || !_acceptPlayerEvents) return;
        final message = value.trim();
        if (message.isEmpty) return;
        _recoverPlayback(message);
      }),
    );
  }

  Future<void> _startPlayback(
    AnimeEpisode episode,
    VoiceoverInfo voice, {
    String? quality,
    bool autoplay = true,
    Duration position = Duration.zero,
    bool retry = false,
  }) async {
    final previousEpisode = _episode;
    final sameEpisode = _isCurrentEpisode(episode);
    if (previousEpisode != null && !sameEpisode) {
      _saveCurrentProgress(position: _checkpoint.position);
    }
    final token = ++_playbackToken;
    _seek.cancelPending();
    _preview?.dispose();
    _tracks?.suspend();
    _preview = null;
    _controls.resetSeekBarHover();
    if (!retry) _recovery.reset();
    _recovery.watchForProgress(expected: false);
    _acceptPlayerEvents = false;
    _shouldPlay = autoplay;
    final knownDuration = sameEpisode ? _totalDuration : Duration.zero;
    _checkpoint.restore(position);
    _lastSavedPositionSecond = position.inSeconds;
    _position.value = _checkpoint.position;
    _buffer.value = Duration.zero;
    _dragPosition.value = null;
    _duration.value = knownDuration > Duration.zero
        ? knownDuration
        : episode.duration ?? Duration.zero;
    _updateState(() {
      _episode = episode;
      _voice = voice;
      _embedFallback = false;
      _completed = false;
      _playing = false;
      _buffering = true;
      _openingStream = true;
    });

    if (_preferEmbed(episode)) {
      await startEmbed(episode, voice, token: token);
      return;
    }

    final qualities = _qualityOptions(episode);
    if (qualities.isEmpty) {
      _recoverPlayback('no playable stream yet');
      return;
    }

    final preferred = _playbackSettings.preferredQuality(qualities);
    var desired = quality ?? (preferred.isEmpty ? _quality : preferred);
    // Resolver-backed episodes start with only «авто» in the list. Pass the
    // saved concrete preference through anyway so Kodik/HDRezka can choose it
    // during the first resolution instead of always opening the best stream.
    if (quality == null && qualities.length == 1 && qualities.first == 'auto') {
      final saved = _playbackSettings.quality.quality;
      if (saved != null) desired = saved;
    }
    final resolved = qualities.contains(desired)
        ? desired
        : (desired != 'auto' && episode.canResolve ? desired : qualities.first);
    _updateState(() => _quality = resolved);

    try {
      // Stop the previous episode while a new URL is being resolved.
      await _player?.pause();
      if (!_isCurrentPlayback(token)) return;
      String actualQuality = resolved;
      ResolvedStream? stream =
          episode.directStreamForQuality(resolved) ??
          _streams.find(episode, resolved);

      if (stream == null) {
        if (!episode.canResolve) {
          if (canEmbed(episode)) {
            await startEmbed(episode, voice, token: token);
            return;
          }
          _recoverPlayback('no playable stream yet');
          return;
        }
        stream = await _repository.resolveStreamDetailed(
          episode,
          quality: resolved,
        );
        if (!_isCurrentPlayback(token)) return;
        if (stream == null || !stream.isPlayable) {
          // Keep the direct path so a temporary outage does not switch to a
          // provider iframe which cannot restore our playback timestamp.
          _recoverPlayback('stream resolver did not return a playable URL');
          return;
        }
      }

      if (!stream.isPlayable || stream.isExpired) {
        _recoverPlayback('stream URL is invalid or has expired');
        return;
      }
      _streams.remember(episode, stream);
      actualQuality = stream.quality ?? resolved;

      if (!_isCurrentPlayback(token)) return;

      if (_backgrounded) {
        _recovery.schedule();
        return;
      }
      _updateState(() {
        _quality = actualQuality;
        _preview = FramePreviewController(
          createFrameExtractor(selectFramePreviewStream(episode, stream!)),
        );
      });

      final player = _ensurePlayer();
      _tracks!.prepare(voice.translation, [
        ...episode.subtitles,
        ...stream.subtitles,
      ]);
      await player.setVolume(_volume);
      if (!_isCurrentPlayback(token)) return;
      await player.setRate(_rate);
      if (!_isCurrentPlayback(token)) return;
      await _controller!.waitUntilInitialized.timeout(
        const Duration(seconds: 30),
      );
      if (!_isCurrentPlayback(token)) return;
      final resumePosition = _checkpoint.position;
      _acceptPlayerEvents = true;
      await player
          .open(
            Media(
              stream.url,
              httpHeaders: stream.headers,
              start: resumePosition > Duration.zero ? resumePosition : null,
            ),
            play: _shouldPlay,
          )
          .timeout(const Duration(seconds: 30));
      if (!_isCurrentPlayback(token)) return;
      _tracks!.activate();
      if (_backgrounded) {
        await player.pause();
        _recovery.schedule();
        return;
      }
      _recovery.watchForProgress(expected: _shouldPlay);
      _library.saveProgress(
        releaseId: _progressId,
        episode: episode.ordinal,
        voice: voice.id,
        positionSeconds: resumePosition.inMilliseconds / 1000,
      );
      _lastSavedPositionSecond = resumePosition.inSeconds;
      revealControls();
      _focusRequest++;
      notifyChanges();
    } catch (error) {
      if (!_isCurrentPlayback(token)) return;
      _recoverPlayback(error);
    }
  }

  void _recoverPlayback(Object error) {
    if (!_active || _isEmbedPlayback || _completed) return;
    assert(() {
      debugPrint('Playback interrupted: $error');
      return true;
    }());
    _acceptPlayerEvents = false;
    _controls.show();
    _updateState(() {
      _buffering = true;
      _playing = false;
    });
    _recovery.schedule();
  }

  Future<void> startEmbed(
    AnimeEpisode episode,
    VoiceoverInfo voice, {
    int? token,
  }) async {
    token ??= ++_playbackToken;
    _tracks?.suspend();
    _preview?.dispose();
    _preview = null;
    _recovery.reset();
    _acceptPlayerEvents = false;
    final player = _player;
    if (player != null) {
      try {
        await player.pause();
      } catch (_) {
        // The native player may already be disposed.
      }
    }
    if (!_isCurrentPlayback(token)) return;
    _controls.show();
    _updateState(() {
      _episode = episode;
      _voice = voice;
      _embedFallback = true;
      _buffering = false;
      _openingStream = false;
      _completed = false;
      _playing = false;
      _quality = episode.embedLabel ?? 'embed';
    });
    _position.value = Duration.zero;
    _duration.value = episode.duration ?? Duration.zero;
    _library.saveProgress(
      releaseId: _progressId,
      episode: episode.ordinal,
      voice: voice.id,
    );
  }

  AnimeEpisode? _firstPlayable(AnimeRelease release) {
    for (final episode in release.episodes) {
      if (episode.hasStream) return episode;
    }
    return null;
  }

  Future<void> selectQuality(String selection) async {
    if (_isEmbedPlayback) return;
    final episode = _episode;
    if (episode == null) return;

    if (selection == 'auto') {
      _playbackSettings.setQuality(VideoQualityPreference.auto);
      final target = _playbackSettings.preferredQuality(
        _qualityOptions(episode),
      );
      if (target.isNotEmpty && target != _quality) {
        await _switchQuality(target);
      } else if (_active) {
        _updateState(() {});
      }
      return;
    }

    final preset = VideoQualityPreference.fromQuality(selection);
    if (preset != null) _playbackSettings.setQuality(preset);
    if (selection == _quality) {
      if (_active) _updateState(() {});
      return;
    }
    await _switchQuality(selection);
  }

  Future<void> _switchQuality(String quality) async {
    if (_isEmbedPlayback) return;
    final episode = _episode;
    final voice = _voice;
    if (episode == null || voice == null || quality == _quality) return;
    final position = _dragPosition.value ?? _position.value;
    await _startPlayback(
      episode,
      voice,
      quality: quality,
      position: position,
      autoplay: _shouldPlay,
    );
  }

  Future<void> _retryPlayback() async {
    if (_isEmbedPlayback) return;
    final episode = _episode;
    final voice = _voice;
    if (episode == null || voice == null) return;
    final token = ++_playbackToken;
    _acceptPlayerEvents = false;
    _streams.invalidate(episode);
    final fresh = await _repository.refreshPlaybackEpisode(
      episode,
      source: source,
      releaseId: releaseId,
    );
    if (!_isCurrentPlayback(token)) return;
    final position = _dragPosition.value ?? _checkpoint.position;
    _embedFallback = false;
    if (_release != null) {
      _release = _release!.copyWith(
        episodes: [
          for (final item in _release!.episodes)
            if (item.ordinal == episode.ordinal) fresh else item,
        ],
      );
    }
    await _startPlayback(
      fresh,
      voice,
      quality: _quality,
      position: position,
      autoplay: _shouldPlay,
      retry: true,
    );
  }

  Future<void> togglePlay() async {
    if (_isEmbedPlayback) return;
    final token = _playbackToken;
    try {
      if (_recovery.recovering || _openingStream) {
        _shouldPlay = !_shouldPlay;
        _recovery.watchForProgress(expected: _shouldPlay);
        if (_acceptPlayerEvents) {
          if (_shouldPlay) {
            await _player?.play();
          } else {
            await _player?.pause();
          }
        }
        if (!_isCurrentPlayback(token)) return;
        if (_active) _updateState(() {});
        revealControls();
        return;
      }
      final player = _player;
      if (player == null) {
        await _retryPlayback();
        return;
      }
      if (_completed) {
        await _replay();
        return;
      }
      if (_playing) {
        _shouldPlay = false;
        _recovery.watchForProgress(expected: false);
        await player.pause();
      } else {
        _shouldPlay = true;
        _recovery.watchForProgress(expected: true);
        await player.play();
      }
      if (!_isCurrentPlayback(token)) return;
      revealControls();
    } catch (error) {
      if (!_isCurrentPlayback(token)) return;
      _recoverPlayback(error);
    }
  }

  Future<void> _replay() async {
    final player = _player;
    if (player == null) return;
    final token = _playbackToken;
    _shouldPlay = true;
    _recovery.reset();
    _updateState(() => _completed = false);
    try {
      await seekTo(Duration.zero);
      if (!_isCurrentPlayback(token)) return;
      await player.play();
      if (!_isCurrentPlayback(token)) return;
      revealControls();
    } catch (error) {
      if (!_isCurrentPlayback(token)) return;
      _recoverPlayback(error);
    }
  }

  Future<void> _performSeek(Duration resolved) async {
    if (!_active || _leaving) return;
    final token = _playbackToken;
    _checkpoint.restore(resolved);
    final player = _player;
    if (player == null || !_acceptPlayerEvents) return;
    try {
      await player.seek(resolved);
      if (!_isCurrentPlayback(token)) return;
      if (!_isEmbedPlayback) {
        _lastSavedPositionSecond = resolved.inSeconds;
        _saveCurrentProgress(position: resolved);
      }
      _recovery.watchForProgress(expected: _shouldPlay);
    } catch (error) {
      if (!_isCurrentPlayback(token)) return;
      _recoverPlayback(error);
    }
  }

  Future<void> seekTo(Duration target) => _seek.seekTo(target);
  Future<void> seekRelative(Duration delta) => _seek.seekRelative(delta);
  void startSeekGesture() {
    _seekInteractionToken++;
    _seek.startGesture();
  }

  void updateSeekGesture(double delta, double width) =>
      _seek.updateGesture(delta, width);
  void endSeekGesture() => _seek.endGesture();
  void cancelSeekGesture() => _seek.cancelGesture();
  List<String> _qualityOptions(AnimeEpisode episode) =>
      _streams.qualityOptions(episode);
  List<String> qualityMenuOptions(AnimeEpisode episode) =>
      _streams.menuOptions(episode);

  Future<void> playEpisode(AnimeEpisode episode) async {
    final voice = _voice;
    if (voice == null) return;
    await _startPlayback(episode, voice);
  }

  void playNext() {
    final episode = _nextEpisode;
    if (episode != null) unawaited(playEpisode(episode));
  }

  void playPrevious() {
    final episode = _previousEpisode;
    if (episode != null) unawaited(playEpisode(episode));
  }

  Future<void> setVolume(double value) async {
    final clamped = value.clamp(0.0, 100.0).toDouble();
    if (clamped > 0) _lastVolume = clamped;
    _updateState(() => _volume = clamped);
    _playbackSettings.setVolume(clamped);
    final player = _player;
    if (player != null) await player.setVolume(clamped);
  }

  void _syncPlaybackPreferences() {
    if (!_active) return;
    if (_volume != _playbackSettings.volume) {
      unawaited(setVolume(_playbackSettings.volume));
    } else {
      _updateState(() {});
    }
  }

  Future<void> skipOpening() async {
    await seekRelative(_playbackSettings.skipDuration);
  }

  Future<void> toggleMute() async {
    if (_volume > 0.01) {
      _lastVolume = _volume;
      await setVolume(0);
    } else {
      await setVolume(_lastVolume <= 0 ? 60 : _lastVolume);
    }
  }

  Future<void> setRate(double rate) async {
    final player = _player;
    _updateState(() => _rate = rate);
    await player?.setRate(rate);
  }

  void revealControls() {
    if (!_active || _leaving) return;
    _controls.reveal();
  }

  bool _playbackAllowsControlsHide() =>
      _active &&
      !_leaving &&
      _playing &&
      _dragPosition.value == null &&
      !_completed &&
      !_buffering &&
      !_openingStream &&
      !_recovery.recovering;

  void prepareToLeave() {
    if (_leaving) return;
    _leaving = true;
    _playbackToken++;
    _acceptPlayerEvents = false;
    _recovery.reset();
    _saveCurrentProgress(
      position: _isEmbedPlayback ? null : _checkpoint.position,
    );
    _controls.cancelHide();
    _seek.stop();
  }

  void _saveCurrentProgress({Duration? position}) {
    final episode = _episode;
    if (episode == null) return;
    final duration = _totalDuration;
    // Credits often play past the point at which people switch episodes.
    // A selected row, an unknown duration or a failed stream isn't a view.
    final watched =
        _completed ||
        (position != null &&
            duration > Duration.zero &&
            position.inMilliseconds >= duration.inMilliseconds * .9);
    _library.saveProgress(
      releaseId: _progressId,
      episode: episode.ordinal,
      voice: _voice?.id ?? defaultVoiceoverId,
      positionSeconds: _completed
          ? 0
          : position == null
          ? null
          : position.inMilliseconds / 1000,
      watched: watched,
    );
  }

  @override
  void dispose() {
    _leaving = true;
    _playbackToken++;
    _playbackSettings.removeListener(_syncPlaybackPreferences);
    _recovery.dispose();
    _controls.dispose();
    _seek.stop();
    _preview?.dispose();
    _tracks?.dispose();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    final player = _player;
    if (player != null) unawaited(player.dispose());
    _seek.dispose();
    super.dispose();
  }
}
