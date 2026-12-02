import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:anishka/ui/icons/app_icons.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/sources/resolved_stream.dart';
import '../../core/models/anime_episode.dart';
import '../../core/models/anime_release.dart';
import '../../core/models/anime_source.dart';
import '../../core/models/voiceover.dart';
import '../../core/repository/unified_repository.dart';
import '../../core/services/app_services.dart';
import '../../core/storage/library_store.dart';
import '../../core/storage/playback_settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/utils/keyboard.dart';
import '../../ui/widgets/embed_frame.dart';
import '../../ui/widgets/gradient_button.dart';
import '../../ui/widgets/video_surface.dart';
import '../../ui/widgets/app_sheet.dart';
import '../../ui/widgets/preference_card.dart';
import '../../ui/widgets/preference_choices.dart';
import 'episode_picker_sheet.dart';
import 'playback_recovery.dart';
import 'frame_extractor.dart';
import 'frame_preview_controller.dart';
import 'player_gestures.dart';
import 'player_seek_bar.dart';
import 'player_controls.dart';
import 'player_settings_panel.dart';
import 'player_speed_panel.dart';
import 'playback_tracks.dart';
import 'player_tracks_panel.dart';

typedef _SeekFeedbackData = ({Duration delta, Duration target});

/// полноэкранный плеер anishka: hls через media_kit и собственные контролы.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.releaseId,
    required this.episodeOrdinal,
    this.voiceId,
    this.source,
  });

  final int releaseId;
  final int episodeOrdinal;
  final String? voiceId;
  final AnimeSource? source;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with WidgetsBindingObserver {
  static const _hideDelay = Duration(seconds: 3);
  static const _seekStep = Duration(seconds: 10);
  static const _seekCoalesceDelay = Duration(milliseconds: 450);

  late final UnifiedRepository _repository;
  late final LibraryStore _library;
  late final PlaybackSettingsStore _playbackSettings;
  final _focusNode = FocusNode(debugLabel: 'player', skipTraversal: true);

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
  bool _controlsVisible = true;
  bool _immersive = false;
  Timer? _hideTimer;

  String _quality = '1080';
  final Map<String, ({ResolvedStream stream, DateTime expiresAt})>
  _resolvedStreams = {};
  FramePreviewController? _preview;
  bool _seekBarHovered = false;
  bool _menuOpen = false;

  /// Quality labels discovered lazily from a resolver for each episode.
  ///
  /// Kodik and HDRezka only reveal 480/720/1080 after the first resolution.
  /// Until then the menu has to say «авто»; once the variants arrive this map
  /// makes the real qualities selectable.
  final Map<String, Set<String>> _discoveredQualities = {};
  bool _embedFallback = false;
  double _volume = 100;
  double _lastVolume = 80;
  double _rate = 1;

  /// Incremented whenever a new playback request starts. Async completions
  /// from older requests are ignored, so quickly switching episodes or
  /// qualities can never overwrite the newest selection.
  int _playbackToken = 0;

  final _position = ValueNotifier<Duration>(Duration.zero);
  final _duration = ValueNotifier<Duration>(Duration.zero);
  final _buffer = ValueNotifier<Duration>(Duration.zero);
  final _dragPosition = ValueNotifier<Duration?>(null);
  final _seekFeedback = ValueNotifier<_SeekFeedbackData?>(null);
  Timer? _seekFeedbackTimer;
  Timer? _seekCommitTimer;
  Duration? _pendingSeekBase;
  Duration? _pendingSeekTarget;
  Duration? _seekGestureStart;
  double _seekGestureSeconds = 0;
  int _lastSavedPositionSecond = -1;

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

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

  String _streamKey(AnimeEpisode episode, String quality) =>
      '${episode.id}::$quality';

  /// Whether the completion of an async playback step still belongs to the
  /// latest request.
  bool _isCurrentPlayback(int token) =>
      mounted && !_leaving && token == _playbackToken;

  /// Whether this platform can render the provider player in-app.
  bool _canEmbed(AnimeEpisode episode) =>
      EmbedFrame.isEmbedSupported &&
      episode.embedUrl?.trim().isNotEmpty == true;

  /// Providers that expose only an embed player cannot be fed to media_kit.
  ///
  /// On web the iframe is the primary path (these players send no CORS
  /// headers). On native platforms a direct resolver is tried first; the
  /// embed is used when no resolver exists or resolution fails.
  bool _preferEmbed(AnimeEpisode episode) {
    if (episode.streamUrl != null) return false;
    if (!_canEmbed(episode)) return false;
    if (kIsWeb) return true;
    return !episode.canResolve;
  }

  bool get _isEmbedPlayback =>
      _embedFallback &&
      EmbedFrame.isEmbedSupported &&
      _episode?.embedUrl?.trim().isNotEmpty == true;

  AnimeEpisode? get _previousEpisode {
    final items = _playableEpisodes;
    final index = items.indexWhere((episode) => episode.id == _episode?.id);
    if (index <= 0) return null;
    return items[index - 1];
  }

  AnimeEpisode? get _nextEpisode {
    final items = _playableEpisodes;
    final index = items.indexWhere((episode) => episode.id == _episode?.id);
    if (index < 0 || index >= items.length - 1) return null;
    return items[index + 1];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_onPlayerFocusChanged);
    _repository = context.read<AppServices>().repository;
    _library = context.read<LibraryStore>();
    _playbackSettings = context.read<PlaybackSettingsStore>();
    _volume = _playbackSettings.volume;
    if (_volume > 0) _lastVolume = _volume;
    _playbackSettings.addListener(_syncPlaybackPreferences);
    _recovery = PlaybackRecovery(
      onRetry: () =>
          _episode == null ? _bootstrap(refresh: true) : _retryPlayback(),
      onChanged: () {
        if (mounted && !_leaving) setState(() => _controlsVisible = true);
      },
    );
    if (_isMobile) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]),
      );
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
      );
      _immersive = true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _leaving) return;
      _focusNode.requestFocus();
      // Bootstrap can update the shared library, after route widgets have built.
      unawaited(_bootstrap());
    });
  }

  @override
  void dispose() {
    _leaving = true;
    _playbackSettings.removeListener(_syncPlaybackPreferences);
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_onPlayerFocusChanged);
    _playbackToken++;
    _recovery.dispose();
    _hideTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    _seekCommitTimer?.cancel();
    _preview?.dispose();
    _tracks?.dispose();
    _focusNode.dispose();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    final player = _player;
    if (player != null) unawaited(player.dispose());
    _position.dispose();
    _duration.dispose();
    _buffer.dispose();
    _dragPosition.dispose();
    _seekFeedback.dispose();
    if (_isMobile) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
      unawaited(
        SystemChrome.setPreferredOrientations(DeviceOrientation.values),
      );
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _backgrounded = true;
      // Native Video pauses on background entry and does not auto-resume.
      // Preserve that deliberate pause instead of treating it as a stall.
      if (!kIsWeb && !_openingStream && !_recovery.recovering) {
        _shouldPlay = false;
      }
      _recovery.suspend();
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      _recovery.resume();
      _recovery.watchForProgress(
        expected:
            _shouldPlay && !_completed && !_isEmbedPlayback && !_loadingRelease,
      );
    }
  }

  Future<void> _bootstrap({bool refresh = false}) async {
    final token = ++_playbackToken;
    setState(() {
      _loadingRelease = true;
    });

    try {
      var provided = widget.source;
      if (provided != null && refresh) {
        provided =
            await _repository.refreshPlaybackSource(provided) ?? provided;
        if (!_isCurrentPlayback(token)) return;
      }
      if (provided != null) {
        final release = provided.release;
        final voice = provided.voiceover;
        if (!_isCurrentPlayback(token)) return;
        _library.syncSnapshot(release);

        AnimeEpisode? episode;
        for (final item in release.episodes) {
          if (item.ordinal == widget.episodeOrdinal && item.hasStream) {
            episode = item;
            break;
          }
        }
        episode ??= _firstPlayable(release);
        if (episode == null) {
          setState(() {
            _release = release;
          });
          _recovery.schedule();
          return;
        }

        final qualities = _qualityOptions(episode);
        final quality = _playbackSettings.preferredQuality(qualities);
        setState(() {
          _release = release;
          _episode = episode;
          _voice = voice;
          _quality = quality.isEmpty ? 'auto' : quality;
          _loadingRelease = false;
        });
        final saved = _library.progressFor(widget.releaseId);
        final resumePosition =
            saved != null &&
                saved.episode == episode.ordinal &&
                saved.voice == voice.id
            ? Duration(milliseconds: (saved.positionSeconds * 1000).round())
            : Duration.zero;
        await _startPlayback(
          episode,
          voice,
          quality: quality,
          position: resumePosition,
          retry: refresh,
        );
        return;
      }

      final release = await _repository.release(
        widget.releaseId,
        refresh: refresh,
      );
      if (!_isCurrentPlayback(token)) return;
      _library.syncSnapshot(release);

      AnimeEpisode? episode;
      for (final item in release.episodes) {
        if (item.ordinal == widget.episodeOrdinal && item.hasStream) {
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
        setState(() {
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

      setState(() {
        _release = release;
        _episode = episode;
        _voice = voice;
        _quality = quality.isEmpty ? 'auto' : quality;
        _loadingRelease = false;
      });

      final saved = _library.progressFor(widget.releaseId);
      final resumePosition =
          saved != null &&
              saved.episode == episode.ordinal &&
              saved.voice == voice.id
          ? Duration(milliseconds: (saved.positionSeconds * 1000).round())
          : Duration.zero;
      await _startPlayback(
        episode,
        voice,
        quality: quality,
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
    unawaited(_applyPlaybackProperties(player));
    return player;
  }

  /// Push decoder/cache preferences into libmpv. Most of these options can be
  /// changed while a video is playing, so switching a preset in the player
  /// takes effect without reopening the episode.
  Future<void> _applyPlaybackProperties([Player? target]) async {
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
        if (!mounted || !_acceptPlayerEvents) return;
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
            setState(() {
              _openingStream = false;
              _buffering = false;
            });
            _scheduleHide();
          } else if (wasRecovering) {
            _scheduleHide();
          }
        }
      }),
    );

    _subscriptions.add(
      stream.duration.listen((value) {
        if (!mounted || !_acceptPlayerEvents || value <= Duration.zero) return;
        _duration.value = value;
        if (!_shouldPlay) {
          _recovery.progressed();
          setState(() {
            _openingStream = false;
            _buffering = false;
          });
        }
      }),
    );

    _subscriptions.add(
      stream.buffer.listen((value) {
        if (!mounted || !_acceptPlayerEvents) return;
        _buffer.value = value;
      }),
    );

    _subscriptions.add(
      stream.playing.listen((value) {
        if (!mounted || !_acceptPlayerEvents) return;
        setState(() {
          _playing = value;
          if (!value) _controlsVisible = true;
        });
        if (value) {
          _scheduleHide();
        } else {
          _hideTimer?.cancel();
        }
      }),
    );

    _subscriptions.add(
      stream.buffering.listen((value) {
        if (!mounted || !_acceptPlayerEvents) return;
        setState(() => _buffering = value);
      }),
    );

    _subscriptions.add(
      stream.completed.listen((value) {
        if (!mounted || !_acceptPlayerEvents) return;
        if (value &&
            _totalDuration > Duration.zero &&
            _checkpoint.position + const Duration(seconds: 3) <
                _totalDuration) {
          _recoverPlayback('stream ended before the episode finished');
          return;
        }
        final shouldAutoPlayNext =
            value && !_completed && _playbackSettings.autoNextEpisode;
        setState(() {
          _completed = value;
          if (value) _controlsVisible = true;
        });
        if (value) {
          _shouldPlay = false;
          _recovery.reset();
          _hideTimer?.cancel();
          if (shouldAutoPlayNext && _nextEpisode != null) {
            unawaited(_playEpisode(_nextEpisode!));
          }
        }
      }),
    );

    _subscriptions.add(
      stream.volume.listen((value) {
        if (!mounted || !_acceptPlayerEvents) return;
        setState(() => _volume = value);
      }),
    );

    _subscriptions.add(
      stream.rate.listen((value) {
        if (!mounted || !_acceptPlayerEvents) return;
        setState(() => _rate = value);
      }),
    );

    _subscriptions.add(
      stream.error.listen((value) {
        if (!mounted || !_acceptPlayerEvents) return;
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
    if (previousEpisode != null && previousEpisode.id != episode.id) {
      _saveCurrentProgress(position: _checkpoint.position);
    }
    final token = ++_playbackToken;
    _seekCommitTimer?.cancel();
    _pendingSeekBase = null;
    _pendingSeekTarget = null;
    _preview?.dispose();
    _tracks?.suspend();
    _preview = null;
    _seekBarHovered = false;
    if (!retry) _recovery.reset();
    _recovery.watchForProgress(expected: false);
    _acceptPlayerEvents = false;
    _shouldPlay = autoplay;
    final knownDuration = _episode?.id == episode.id
        ? _totalDuration
        : Duration.zero;
    _checkpoint.restore(position);
    _lastSavedPositionSecond = position.inSeconds;
    _position.value = _checkpoint.position;
    _buffer.value = Duration.zero;
    _dragPosition.value = null;
    _duration.value = knownDuration > Duration.zero
        ? knownDuration
        : episode.duration ?? Duration.zero;
    setState(() {
      _episode = episode;
      _voice = voice;
      _embedFallback = false;
      _completed = false;
      _playing = false;
      _buffering = true;
      _openingStream = true;
    });

    if (_preferEmbed(episode)) {
      await _startEmbed(episode, voice, token: token);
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
    setState(() => _quality = resolved);

    try {
      // Stop the previous episode while a new URL is being resolved.
      await _player?.pause();
      if (!_isCurrentPlayback(token)) return;
      ResolvedStream? stream;
      String actualQuality = resolved;
      final direct = episode.hlsForQuality(resolved);
      if (direct != null && direct.isNotEmpty) {
        stream = ResolvedStream(
          url: direct,
          headers: episode.streamHeaders,
          kind: StreamKind.fromUrl(direct),
        );
      } else {
        final cached = _resolvedStreams[_streamKey(episode, resolved)];
        if (cached != null &&
            cached.expiresAt.isAfter(DateTime.now()) &&
            !cached.stream.isExpired) {
          stream = cached.stream;
        }
      }

      if (stream == null) {
        if (!episode.canResolve) {
          if (_canEmbed(episode)) {
            await _startEmbed(episode, voice, token: token);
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
      _rememberResolvedStream(episode, stream);
      actualQuality = stream.quality ?? resolved;

      if (!_isCurrentPlayback(token)) return;

      if (_backgrounded) {
        _recovery.schedule();
        return;
      }
      setState(() {
        _quality = actualQuality;
        // Prefer a small direct rendition for extraction, carrying the exact
        // headers and signed URL obtained from the selected source.
        final previewStream =
            stream!.variants['480'] ?? stream.variants['720'] ?? stream;
        final previewUrl = episode.hls480 ?? episode.hls720;
        _preview = FramePreviewController(
          createFrameExtractor(
            previewUrl == null
                ? previewStream
                : previewStream.copyWith(url: previewUrl),
          ),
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
        releaseId: widget.releaseId,
        episode: episode.ordinal,
        voice: voice.id,
        positionSeconds: resumePosition.inMilliseconds / 1000,
      );
      _lastSavedPositionSecond = resumePosition.inSeconds;
      _revealControls();
      _focusNode.requestFocus();
    } catch (error) {
      if (!_isCurrentPlayback(token)) return;
      _recoverPlayback(error);
    }
  }

  void _recoverPlayback(Object error) {
    if (!mounted || _isEmbedPlayback || _completed) return;
    assert(() {
      debugPrint('Playback interrupted: $error');
      return true;
    }());
    _acceptPlayerEvents = false;
    _hideTimer?.cancel();
    setState(() {
      _buffering = true;
      _playing = false;
      _controlsVisible = true;
    });
    _recovery.schedule();
  }

  /// Keep playback in-app using the provider's embedded player.
  Future<void> _startEmbed(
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
    setState(() {
      _episode = episode;
      _voice = voice;
      _embedFallback = true;
      _buffering = false;
      _openingStream = false;
      _completed = false;
      _playing = false;
      _controlsVisible = true;
      _quality = episode.embedLabel ?? 'embed';
    });
    _position.value = Duration.zero;
    _duration.value = episode.duration ?? Duration.zero;
    _library.saveProgress(
      releaseId: widget.releaseId,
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

  List<String> _qualityOptions(AnimeEpisode episode) {
    final options = [
      if (episode.hls1080 != null) '1080',
      if (episode.hls720 != null) '720',
      if (episode.hls480 != null) '480',
    ];
    if (options.isNotEmpty) return options;

    // Resolver-backed sources (Kodik, HDRezka, ...) only expose their real
    // qualities after the first stream resolution.
    final discovered = _discoveredQualities[episode.id];
    if (discovered != null && discovered.isNotEmpty) {
      final sorted = discovered.toList()
        ..sort(
          (a, b) => (int.tryParse(b) ?? 0).compareTo(int.tryParse(a) ?? 0),
        );
      return sorted;
    }

    if (episode.streamUrl != null || episode.canResolve) {
      return ['auto'];
    }
    return options;
  }

  /// Quality menu contents including the persistent «авто» mode.
  List<String> _qualityMenuOptions(AnimeEpisode episode) {
    final options = _qualityOptions(episode);
    if (options.isEmpty) return const [];
    if (options.contains('auto')) return options;
    return ['auto', ...options];
  }

  /// Store a resolved stream and every quality variant that came with it.
  void _rememberResolvedStream(AnimeEpisode episode, ResolvedStream stream) {
    final labels = <String>{};

    void remember(ResolvedStream value) {
      final label = value.quality?.trim();
      if (label == null || label.isEmpty) return;
      labels.add(label);
      _resolvedStreams[_streamKey(episode, label)] = (
        stream: value,
        expiresAt: DateTime.now().add(const Duration(minutes: 10)),
      );
    }

    remember(stream);
    for (final variant in stream.variants.values) {
      remember(variant);
    }

    // A single stream is still shown as «авто»: there is nothing to choose.
    if (labels.length > 1) {
      _discoveredQualities[episode.id] = labels;
    }
  }

  /// Apply a quality selected either from the top bar or the settings sheet.
  ///
  /// Picking a concrete label also makes it the saved preference, while
  /// picking «авто» restores automatic selection (highest available quality)
  /// without losing the actual stream quality used for playback.
  Future<void> _selectQuality(String selection) async {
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
      } else if (mounted) {
        setState(() {});
      }
      return;
    }

    final preset = VideoQualityPreference.fromQuality(selection);
    if (preset != null) _playbackSettings.setQuality(preset);
    if (selection == _quality) {
      if (mounted) setState(() {});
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
    _resolvedStreams.removeWhere((key, _) => key.startsWith('${episode.id}::'));
    final fresh = await _repository.refreshPlaybackEpisode(
      episode,
      source: widget.source,
      releaseId: widget.releaseId,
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

  Future<void> _togglePlay() async {
    if (_isEmbedPlayback) return;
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
        if (mounted) setState(() {});
        _revealControls();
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
      _revealControls();
    } catch (error) {
      _recoverPlayback(error);
    }
  }

  Future<void> _replay() async {
    final player = _player;
    if (player == null) return;
    _shouldPlay = true;
    _recovery.reset();
    setState(() => _completed = false);
    try {
      await _seekTo(Duration.zero);
      await player.play();
      _revealControls();
    } catch (error) {
      _recoverPlayback(error);
    }
  }

  Duration _clampSeekTarget(Duration target) {
    final total = _totalDuration;
    var milliseconds = target.inMilliseconds;
    if (milliseconds < 0) milliseconds = 0;
    if (total > Duration.zero) {
      milliseconds = math.min(milliseconds, total.inMilliseconds);
    }
    return Duration(milliseconds: milliseconds);
  }

  Future<void> _seekTo(Duration target) async {
    _seekCommitTimer?.cancel();
    _pendingSeekBase = null;
    _pendingSeekTarget = null;
    final player = _player;
    final resolved = _clampSeekTarget(target);
    _checkpoint.restore(resolved);
    _position.value = resolved;
    if (player == null || !_acceptPlayerEvents) return;
    try {
      await player.seek(resolved);
      if (!_isEmbedPlayback) {
        _lastSavedPositionSecond = resolved.inSeconds;
        _saveCurrentProgress(position: resolved);
      }
      _recovery.watchForProgress(expected: _shouldPlay);
    } catch (error) {
      _recoverPlayback(error);
    }
  }

  Future<void> _seekRelative(Duration delta) async {
    final current = _pendingSeekTarget ?? _position.value;
    final target = _clampSeekTarget(current + delta);
    if (target == current) return;
    _queueSeekTarget(target);
    _revealControls();
  }

  void _queueSeekTarget(Duration target) {
    final base = _pendingSeekBase ?? _position.value;
    final resolved = _clampSeekTarget(target);
    if (resolved == (_pendingSeekTarget ?? base)) {
      if (_pendingSeekTarget != null) _schedulePendingSeekCommit();
      return;
    }
    _pendingSeekBase = base;
    _pendingSeekTarget = resolved;
    _showSeekFeedback(resolved - base, resolved);
    _schedulePendingSeekCommit();
  }

  void _schedulePendingSeekCommit() {
    _seekCommitTimer?.cancel();
    _seekCommitTimer = Timer(_seekCoalesceDelay, () {
      unawaited(_commitPendingSeek());
    });
  }

  Future<void> _commitPendingSeek() async {
    final target = _pendingSeekTarget;
    final base = _pendingSeekBase;
    _seekCommitTimer?.cancel();
    _seekCommitTimer = null;
    if (target == null || base == null) return;
    _pendingSeekBase = null;
    _pendingSeekTarget = null;
    if (target == base) return;
    await _seekTo(target);
  }

  void _showSeekFeedback(
    Duration delta,
    Duration target, {
    bool autoHide = true,
  }) {
    _seekFeedbackTimer?.cancel();
    _seekFeedback.value = (delta: delta, target: target);
    if (!autoHide) return;
    _seekFeedbackTimer = Timer(const Duration(milliseconds: 850), () {
      if (!mounted) return;
      _seekFeedback.value = null;
    });
  }

  void _handleDoubleTap(Offset position) {
    final width = context.size?.width ?? MediaQuery.sizeOf(context).width;
    final leftSide = position.dx < width / 2;
    unawaited(_seekRelative(leftSide ? -_seekStep : _seekStep));
  }

  void _handleSeekDragStart(DragStartDetails details) {
    if (_player == null) return;
    _hideTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    _seekCommitTimer?.cancel();
    _seekGestureStart = _pendingSeekTarget ?? _position.value;
    _seekGestureSeconds = 0;
    _dragPosition.value = _seekGestureStart;
    if (!_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    final pendingBase = _pendingSeekBase;
    _showSeekFeedback(
      pendingBase == null ? Duration.zero : _seekGestureStart! - pendingBase,
      _seekGestureStart!,
      autoHide: false,
    );
  }

  void _handleSeekDragUpdate(DragUpdateDetails details, double width) {
    final start = _seekGestureStart;
    if (start == null || width <= 0) return;
    // Scale with the episode: short clips stay precise, long videos need a
    // wider range, and a full swipe can always cover a few minutes.
    final totalSeconds = _totalDuration.inSeconds;
    final span = totalSeconds <= 0
        ? 180.0
        : (totalSeconds * 0.2).clamp(120, 300).toDouble();
    _seekGestureSeconds += details.delta.dx / width * span;
    final target = _clampSeekTarget(
      start + Duration(milliseconds: (_seekGestureSeconds * 1000).round()),
    );
    _dragPosition.value = target;
    _showSeekFeedback(target - start, target, autoHide: false);
  }

  void _handleSeekDragEnd(DragEndDetails details) {
    final start = _seekGestureStart;
    final target = _dragPosition.value;
    _seekGestureStart = null;
    _seekGestureSeconds = 0;
    _dragPosition.value = null;
    if (start == null || target == null) {
      _seekFeedback.value = null;
      _revealControls();
      return;
    }
    _queueSeekTarget(target);
    _revealControls();
  }

  void _handleSeekDragCancel() {
    _seekGestureStart = null;
    _seekGestureSeconds = 0;
    _dragPosition.value = null;
    if (_pendingSeekTarget != null) {
      _schedulePendingSeekCommit();
    } else {
      _seekFeedback.value = null;
    }
    _revealControls();
  }

  Future<void> _playEpisode(AnimeEpisode episode) async {
    final voice = _voice;
    if (voice == null) return;
    await _startPlayback(episode, voice);
  }

  Future<void> _openEpisodePicker() async {
    final release = _release;
    final voice = _voice;
    if (release == null || voice == null) return;
    _hideTimer?.cancel();
    _menuOpen = true;
    setState(() => _controlsVisible = true);

    final selected = await showEpisodePickerSheet(
      context,
      episodes: release.episodes,
      voiceTitle: voice.title,
      currentOrdinal: _episode?.ordinal,
    );
    if (!mounted) return;
    _menuOpen = false;
    _revealControls();
    _focusNode.requestFocus();
    if (selected == null) return;
    if (selected.ordinal == _episode?.ordinal) {
      return;
    }
    await _startPlayback(selected, voice);
  }

  Future<void> _openPlaybackSettings() async {
    _hideTimer?.cancel();
    _menuOpen = true;
    setState(() => _controlsVisible = true);

    await showAppSheet<void>(
      context,
      title: 'настройки плеера',
      icon: AppIcons.gear,
      builder: (context) => PlayerSettingsPanel(
        settings: _playbackSettings,
        tracksPanel: _tracks == null
            ? null
            : PlayerTracksPanel(controller: _tracks!),
        onChanged: () => unawaited(_applyPlaybackProperties()),
      ),
    );
    if (!mounted) return;
    _menuOpen = false;
    _revealControls();
    _focusNode.requestFocus();
  }

  Future<void> _setVolume(double value) async {
    final clamped = value.clamp(0.0, 100.0).toDouble();
    if (clamped > 0) _lastVolume = clamped;
    setState(() => _volume = clamped);
    _playbackSettings.setVolume(clamped);
    final player = _player;
    if (player != null) await player.setVolume(clamped);
  }

  void _syncPlaybackPreferences() {
    if (!mounted) return;
    if (_volume != _playbackSettings.volume) {
      unawaited(_setVolume(_playbackSettings.volume));
    } else {
      setState(() {});
    }
  }

  Future<void> _skipOpening() async {
    await _seekRelative(_playbackSettings.skipDuration);
  }

  Future<void> _openSpeedMenu() async {
    _hideTimer?.cancel();
    _menuOpen = true;
    await showAppSheet<void>(
      context,
      title: 'скорость воспроизведения',
      icon: AppIcons.speedometer,
      subtitle: 'обычная скорость — 1×',
      builder: (context) => PlayerSpeedPanel(
        rate: _rate,
        onChanged: (value) => unawaited(_setRate(value)),
      ),
    );
    if (!mounted) return;
    _menuOpen = false;
    _revealControls();
    _focusNode.requestFocus();
  }

  Future<void> _openQualityMenu() async {
    final episode = _episode;
    if (episode == null) return;
    _hideTimer?.cancel();
    _menuOpen = true;
    final options = _qualityMenuOptions(episode);
    await showAppSheet<void>(
      context,
      title: 'качество видео',
      icon: AppIcons.highDefinition,
      subtitle: 'выбор сохраняется для следующих серий',
      builder: (context) => PreferenceCard(
        title: 'разрешение',
        icon: AppIcons.highDefinition,
        child: PreferenceChoices<String>(
          value: _displayQuality,
          options: [
            for (final quality in options)
              PreferenceOption(
                value: quality,
                title: _qualityLabel(quality),
                subtitle: switch (quality) {
                  'auto' => 'лучшее доступное качество',
                  '1080' => 'максимальная чёткость',
                  '720' => 'баланс чёткости и трафика',
                  '480' => 'меньше трафика',
                  _ => null,
                },
              ),
          ],
          onChanged: (quality) {
            Navigator.of(context).pop();
            unawaited(_selectQuality(quality));
          },
        ),
      ),
    );
    if (!mounted) return;
    _menuOpen = false;
    _revealControls();
    _focusNode.requestFocus();
  }

  Future<void> _openTracksMenu() async {
    final tracks = _tracks;
    if (tracks == null || _isEmbedPlayback) return;
    _hideTimer?.cancel();
    _menuOpen = true;
    await showAppSheet<void>(
      context,
      title: 'аудио и субтитры',
      icon: AppIcons.subtitles,
      subtitle: 'выбор языка сохраняется для следующих серий',
      builder: (context) => PlayerTracksPanel(controller: tracks),
    );
    if (!mounted) return;
    _menuOpen = false;
    _revealControls();
    _focusNode.requestFocus();
  }

  Future<void> _toggleMute() async {
    if (_volume > 0.01) {
      _lastVolume = _volume;
      await _setVolume(0);
    } else {
      await _setVolume(_lastVolume <= 0 ? 60 : _lastVolume);
    }
  }

  Future<void> _setRate(double rate) async {
    final player = _player;
    setState(() => _rate = rate);
    await player?.setRate(rate);
  }

  Future<void> _toggleImmersive() async {
    if (!_isMobile) return;
    final next = !_immersive;
    setState(() => _immersive = next);
    await SystemChrome.setEnabledSystemUIMode(
      next ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    _revealControls();
  }

  void _revealControls() {
    _hideTimer?.cancel();
    if (!mounted || _leaving) return;
    if (!_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    _scheduleHide();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!_playing ||
        _menuOpen ||
        _seekBarHovered ||
        _dragPosition.value != null ||
        _completed ||
        _buffering ||
        _openingStream ||
        (_focusNode.hasFocus &&
            !_focusNode.hasPrimaryFocus &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional) ||
        _recovery.recovering) {
      return;
    }
    _hideTimer = Timer(_hideDelay, () {
      if (!mounted) return;
      if (!_playing) return;
      setState(() => _controlsVisible = false);
    });
  }

  void _onPlayerFocusChanged() {
    if (!mounted ||
        !_focusNode.hasFocus ||
        FocusManager.instance.highlightMode != FocusHighlightMode.traditional) {
      return;
    }
    _revealControls();
  }

  void _prepareToLeave() {
    if (_leaving) return;
    _leaving = true;
    _playbackToken++;
    _acceptPlayerEvents = false;
    _recovery.reset();
    _saveCurrentProgress(
      position: _isEmbedPlayback ? null : _checkpoint.position,
    );
    _hideTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    _seekCommitTimer?.cancel();
  }

  void _saveCurrentProgress({Duration? position}) {
    final episode = _episode;
    if (episode == null) return;
    _library.saveProgress(
      releaseId: widget.releaseId,
      episode: episode.ordinal,
      voice: _voice?.id ?? defaultVoiceoverId,
      positionSeconds: position == null ? null : position.inMilliseconds / 1000,
    );
  }

  void _goBack() {
    if (_leaving) return;
    _prepareToLeave();
    final source = widget.source;
    final shikimoriId = source?.shikimoriAnime.id ?? _release?.shikimoriId ?? 0;
    final voiceId = _voice?.id ?? source?.voiceover.id ?? widget.voiceId;
    if (shikimoriId <= 0 || voiceId == null) {
      context.go(shikimoriId > 0 ? '/anime/shikimori/$shikimoriId' : '/');
      return;
    }
    final ordinal = _episode?.ordinal ?? widget.episodeOrdinal;
    context.go(
      '/anime/shikimori/$shikimoriId/voices/${Uri.encodeComponent(voiceId)}'
      '/episodes?episode=$ordinal',
      extra: source == null
          ? null
          : AnimeWithSources(
              shikimoriAnime: source.shikimoriAnime,
              sources: [
                AnimeSource(
                  id: source.id,
                  shikimoriAnime: source.shikimoriAnime,
                  release: _release ?? source.release,
                  voiceover: _voice ?? source.voiceover,
                  sourceType: source.sourceType,
                ),
              ],
            ),
    );
  }

  bool _dismissOpenMenu() {
    if (!_menuOpen) return false;
    Navigator.of(context).maybePop();
    _menuOpen = false;
    _revealControls();
    _focusNode.requestFocus();
    return true;
  }

  Future<void> _openExternal() async {
    final url = _episode?.embedUrl;
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      // Keep the in-app retry running if no external browser is available.
      assert(() {
        debugPrint('External player unavailable: $error');
        return true;
      }());
    }
  }

  Widget _guardPlayerRoute(Widget child) => PopScope<void>(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) {
      if (didPop) {
        _prepareToLeave();
      } else {
        _goBack();
      }
    },
    child: child,
  );

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || isEditingText || hasShortcutModifier) {
      return KeyEventResult.ignored;
    }
    final repeat = event is KeyRepeatEvent;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.tab) {
      _revealControls();
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.escape) {
      if (repeat) return KeyEventResult.handled;
      if (clearKeyboardNavigationFocus()) {
        _focusNode.requestFocus();
        return KeyEventResult.handled;
      }
      if (_dismissOpenMenu()) return KeyEventResult.handled;
      _goBack();
      return KeyEventResult.handled;
    }

    // Let focused controls activate and adjust themselves with their own keys.
    if (!_focusNode.hasPrimaryFocus &&
        (key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown)) {
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.keyK ||
        key == LogicalKeyboardKey.mediaPlayPause) {
      if (repeat) return KeyEventResult.handled;
      unawaited(_togglePlay());
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowLeft) {
      unawaited(_seekRelative(-_seekStep));
      _revealControls();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      unawaited(_seekRelative(_seekStep));
      _revealControls();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      unawaited(_setVolume(_volume + 5));
      _revealControls();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      unawaited(_setVolume(_volume - 5));
      _revealControls();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyM) {
      unawaited(_toggleMute());
      _revealControls();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF) {
      unawaited(_toggleImmersive());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyO) {
      unawaited(_skipOpening());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyN || key == LogicalKeyboardKey.keyP) {
      final target = key == LogicalKeyboardKey.keyN
          ? _nextEpisode
          : _previousEpisode;
      if (target != null) unawaited(_playEpisode(target));
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final release = _release;
    final episode = _episode;
    final controller = _controller;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 900 || MediaQuery.sizeOf(context).height < 500;

    if (_isEmbedPlayback && !_loadingRelease) {
      final embedEpisode = episode!;
      return _guardPlayerRoute(
        _EmbedPlayerScaffold(
          title: release?.displayTitle ?? '',
          episodeLabel:
              '${embedEpisode.displayName} · ${_voice?.title ?? 'озвучка'}',
          playerLabel: embedEpisode.embedLabel ?? '',
          embedUrl: embedEpisode.embedUrl!,
          onBack: _goBack,
          onEpisodes: _openEpisodePicker,
        ),
      );
    }

    return _guardPlayerRoute(
      Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _onKeyEvent,
          child: MouseRegion(
            onHover: (_) => _revealControls(),
            cursor: _controlsVisible
                ? SystemMouseCursors.basic
                : SystemMouseCursors.none,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Colors.black),
                if (controller != null && !_loadingRelease)
                  Center(child: VideoSurface(controller: controller)),
                if (_loadingRelease) ...[
                  const _PlayerLoading(),
                  Positioned(
                    top: 0,
                    left: 0,
                    child: SafeArea(
                      right: false,
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 16, top: 12),
                        child: PlayerControlButton(
                          tooltip: 'назад',
                          icon: AppIcons.arrowLeft,
                          onPressed: _goBack,
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  Positioned.fill(
                    child: PlayerSurfaceGestures(
                      mobile: _isMobile,
                      controlsVisible: _controlsVisible,
                      onSurfaceTap: _dismissOpenMenu,
                      onReveal: _revealControls,
                      onTogglePlay: () => unawaited(_togglePlay()),
                      onDoubleTap: _handleDoubleTap,
                      onSeekStart: _handleSeekDragStart,
                      onSeekUpdate: _handleSeekDragUpdate,
                      onSeekEnd: _handleSeekDragEnd,
                      onSeekCancel: _handleSeekDragCancel,
                    ),
                  ),
                  _TopBar(
                    onBack: _goBack,
                    onActivity: _revealControls,
                    visible: _controlsVisible,
                    compact: compact,
                    title: release?.displayTitle ?? '',
                    episodeLabel: episode == null
                        ? ''
                        : '${episode.displayName} · ${_voice?.title ?? 'озвучка'}',
                    quality: _displayQuality,
                    qualities: episode == null || _isEmbedPlayback
                        ? const []
                        : _qualityMenuOptions(episode),
                    onQuality: () => unawaited(_openQualityMenu()),
                    onEpisodes: _openEpisodePicker,
                    onSettings: () => unawaited(_openPlaybackSettings()),
                    onTracks: () => unawaited(_openTracksMenu()),
                  ),
                  _BottomBar(
                    onActivity: _revealControls,
                    visible: _controlsVisible,
                    preview: _preview,
                    onHoverChanged: (value) {
                      _seekBarHovered = value;
                      if (value) {
                        _hideTimer?.cancel();
                      } else {
                        _scheduleHide();
                      }
                    },
                    compact: compact,
                    playing: _openingStream || _recovery.recovering
                        ? _shouldPlay
                        : _playing,
                    completed: _completed,
                    onFinished: _goBack,
                    leadDuration: _playbackSettings.episodeActionLeadDuration,
                    hasPrevious: _previousEpisode != null,
                    hasNext: _nextEpisode != null,
                    volume: _volume,
                    rate: _rate,
                    immersive: _immersive,
                    showImmersive: _isMobile,
                    position: _position,
                    duration: _duration,
                    buffer: _buffer,
                    dragPosition: _dragPosition,
                    fallbackDuration: episode?.duration ?? Duration.zero,
                    onTogglePlay: _togglePlay,
                    onPrevious: _previousEpisode == null
                        ? null
                        : () => unawaited(_playEpisode(_previousEpisode!)),
                    onNext: _nextEpisode == null
                        ? null
                        : () => unawaited(_playEpisode(_nextEpisode!)),
                    onSeekBack: () => _seekRelative(-_seekStep),
                    onSeekForward: () => _seekRelative(_seekStep),
                    skipDuration: _playbackSettings.skipDuration,
                    onSkip: _skipOpening,
                    onVolume: (value) => unawaited(_setVolume(value)),
                    onToggleMute: _toggleMute,
                    onRate: () => unawaited(_openSpeedMenu()),
                    onImmersive: _toggleImmersive,
                    onSeekStart: () {
                      _hideTimer?.cancel();
                    },
                    onSeekChanged: (value) {
                      _dragPosition.value = value;
                    },
                    onSeekEnd: (value) async {
                      await _seekTo(value);
                      _dragPosition.value = null;
                      _revealControls();
                    },
                  ),
                  if (!_controlsVisible)
                    Positioned(
                      right: compact ? 14 : 26,
                      bottom: compact ? 124 : 112,
                      child: _EpisodeEndAction(
                        position: _position,
                        duration: _duration,
                        fallbackDuration: episode?.duration ?? Duration.zero,
                        leadDuration:
                            _playbackSettings.episodeActionLeadDuration,
                        completed: _completed,
                        hasNext: _nextEpisode != null,
                        onNext: () {
                          final next = _nextEpisode;
                          if (next != null) unawaited(_playEpisode(next));
                        },
                        onFinished: _goBack,
                      ),
                    ),
                  _CenterOverlay(
                    playing: _playing,
                    buffering:
                        _buffering || _openingStream || _recovery.recovering,
                    recovering: _recovery.recovering,
                    completed: _completed,
                    controlsVisible: _controlsVisible,
                    onPlay: _togglePlay,
                    onAlternativePlayer: episode?.embedUrl?.isNotEmpty == true
                        ? () {
                            if (_canEmbed(episode!) && _voice != null) {
                              unawaited(_startEmbed(episode, _voice!));
                            } else {
                              unawaited(_openExternal());
                            }
                          }
                        : null,
                    alternativePlayerLabel: EmbedFrame.isEmbedSupported
                        ? 'встроенный плеер'
                        : 'открыть в браузере',
                  ),
                  _SeekFeedback(feedback: _seekFeedback),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Layout for provider-embedded playback.
///
/// The iframe sits below a solid header instead of under a translucent
/// overlay: HTML platform views are rendered by the browser above Flutter's
/// canvas, so stacking controls on top of them is unreliable.
class _EmbedPlayerScaffold extends StatelessWidget {
  const _EmbedPlayerScaffold({
    required this.title,
    required this.episodeLabel,
    required this.playerLabel,
    required this.embedUrl,
    required this.onBack,
    required this.onEpisodes,
  });

  final String title;
  final String episodeLabel;
  final String playerLabel;
  final String embedUrl;
  final VoidCallback onBack;
  final VoidCallback onEpisodes;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 640;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(
        children: [
          ColoredBox(
            color: AppColors.background,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    PlayerControlButton(
                      tooltip: 'назад',
                      icon: AppIcons.arrowLeft,
                      onPressed: onBack,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.display,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              letterSpacing: -0.3,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            episodeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.body,
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (playerLabel.isNotEmpty && !compact) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          playerLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    PlayerControlButton(
                      icon: AppIcons.filmStrip,
                      tooltip: 'выбрать серию',
                      onPressed: onEpisodes,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: EmbedFrame(url: embedUrl, title: title),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.onBack,
    required this.visible,
    required this.onActivity,
    required this.compact,
    required this.title,
    required this.episodeLabel,
    required this.quality,
    required this.qualities,
    required this.onQuality,
    required this.onEpisodes,
    required this.onSettings,
    required this.onTracks,
  });

  final bool visible;
  final VoidCallback onBack;
  final VoidCallback onActivity;
  final bool compact;
  final String title;
  final String episodeLabel;
  final String quality;
  final List<String> qualities;
  final VoidCallback onQuality;
  final VoidCallback onEpisodes;
  final VoidCallback onSettings;
  final VoidCallback onTracks;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        child: IgnorePointer(
          ignoring: !visible,
          child: PlayerControlPanel(
            key: const ValueKey('player-top-panel'),
            onActivity: onActivity,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xB3000000),
                    Color(0x59000000),
                    Color(0x00000000),
                  ],
                  stops: [0, 0.5, 1],
                ),
              ),
              padding: EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: SafeArea(
                bottom: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PlayerControlButton(
                      tooltip: 'назад',
                      icon: AppIcons.arrowLeft,
                      onPressed: onBack,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AppFonts.display,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              height: 1.25,
                              letterSpacing: -0.3,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            episodeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.body,
                              fontSize: 11,
                              color: AppColors.textSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (qualities.isNotEmpty) ...[
                      PlayerControlButton(
                        tooltip: 'качество',
                        icon: AppIcons.highDefinition,
                        label: compact ? null : _qualityLabel(quality),
                        onPressed: onQuality,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (!compact) ...[
                      PlayerControlButton(
                        icon: AppIcons.subtitles,
                        tooltip: 'аудио и субтитры',
                        onPressed: onTracks,
                      ),
                      const SizedBox(width: 8),
                    ],
                    PlayerControlButton(
                      icon: AppIcons.gear,
                      tooltip: 'настройки видео',
                      onPressed: onSettings,
                    ),
                    const SizedBox(width: 8),
                    PlayerControlButton(
                      icon: AppIcons.filmStrip,
                      tooltip: 'выбрать серию',
                      onPressed: onEpisodes,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.visible,
    required this.onActivity,
    required this.preview,
    required this.onHoverChanged,
    required this.compact,
    required this.playing,
    required this.completed,
    required this.onFinished,
    required this.leadDuration,
    required this.hasPrevious,
    required this.hasNext,
    required this.volume,
    required this.rate,
    required this.immersive,
    required this.showImmersive,
    required this.position,
    required this.duration,
    required this.buffer,
    required this.dragPosition,
    required this.fallbackDuration,
    required this.onTogglePlay,
    required this.onPrevious,
    required this.onNext,
    required this.onSeekBack,
    required this.onSeekForward,
    required this.skipDuration,
    required this.onSkip,
    required this.onVolume,
    required this.onToggleMute,
    required this.onRate,
    required this.onImmersive,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
  });

  final bool visible;
  final VoidCallback onActivity;
  final FramePreviewController? preview;
  final ValueChanged<bool> onHoverChanged;
  final bool compact;
  final bool playing;
  final bool completed;
  final VoidCallback onFinished;
  final Duration leadDuration;
  final bool hasPrevious;
  final bool hasNext;
  final double volume;
  final double rate;
  final bool immersive;
  final bool showImmersive;
  final ValueNotifier<Duration> position;
  final ValueNotifier<Duration> duration;
  final ValueNotifier<Duration> buffer;
  final ValueNotifier<Duration?> dragPosition;
  final Duration fallbackDuration;
  final Future<void> Function() onTogglePlay;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final Future<void> Function() onSeekBack;
  final Future<void> Function() onSeekForward;
  final ValueChanged<double> onVolume;
  final Future<void> Function() onToggleMute;
  final VoidCallback onRate;
  final Duration skipDuration;
  final Future<void> Function() onSkip;
  final Future<void> Function() onImmersive;
  final VoidCallback onSeekStart;
  final ValueChanged<Duration> onSeekChanged;
  final ValueChanged<Duration> onSeekEnd;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        child: IgnorePointer(
          ignoring: !visible,
          child: PlayerControlPanel(
            key: const ValueKey('player-bottom-panel'),
            onActivity: onActivity,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Color(0xCC000000),
                    Color(0x59000000),
                    Color(0x00000000),
                  ],
                  stops: [0, 0.5, 1],
                ),
              ),
              padding: EdgeInsets.fromLTRB(
                compact ? 14 : 26,
                28,
                compact ? 14 : 26,
                10,
              ),
              child: SafeArea(
                top: false,
                child: PlayerBottomControls(
                  seekBar: _SeekRow(
                    preview: preview,
                    onHoverChanged: onHoverChanged,
                    position: position,
                    duration: duration,
                    buffer: buffer,
                    dragPosition: dragPosition,
                    fallbackDuration: fallbackDuration,
                    onSeekStart: onSeekStart,
                    onSeekChanged: onSeekChanged,
                    onSeekEnd: onSeekEnd,
                  ),
                  playing: playing,
                  completed: completed,
                  completionAction: _EpisodeEndAction(
                    position: position,
                    duration: duration,
                    fallbackDuration: fallbackDuration,
                    leadDuration: leadDuration,
                    completed: completed,
                    hasNext: hasNext,
                    onNext: onNext,
                    onFinished: onFinished,
                  ),
                  volume: volume,
                  rate: rate,
                  skipDuration: skipDuration,
                  onPlay: () => unawaited(onTogglePlay()),
                  onPrevious: hasPrevious ? onPrevious : null,
                  onNext: hasNext ? onNext : null,
                  onSeekBack: () => unawaited(onSeekBack()),
                  onSeekForward: () => unawaited(onSeekForward()),
                  onSkip: () => unawaited(onSkip()),
                  onVolume: onVolume,
                  onMute: () => unawaited(onToggleMute()),
                  onSpeed: onRate,
                  immersive: immersive,
                  onFullscreen: showImmersive
                      ? () => unawaited(onImmersive())
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EpisodeEndAction extends StatelessWidget {
  const _EpisodeEndAction({
    required this.position,
    required this.duration,
    required this.fallbackDuration,
    required this.leadDuration,
    required this.completed,
    required this.hasNext,
    required this.onNext,
    required this.onFinished,
  });

  final ValueListenable<Duration> position;
  final ValueListenable<Duration> duration;
  final Duration fallbackDuration;
  final Duration leadDuration;
  final bool completed;
  final bool hasNext;
  final VoidCallback? onNext;
  final VoidCallback onFinished;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Duration>(
    valueListenable: position,
    builder: (context, current, _) => ValueListenableBuilder<Duration>(
      valueListenable: duration,
      builder: (context, known, _) {
        final total = known > Duration.zero ? known : fallbackDuration;
        if (!completed && total <= Duration.zero) {
          return const SizedBox.shrink();
        }

        final remaining = Duration(
          milliseconds: (total.inMilliseconds - current.inMilliseconds).clamp(
            0,
            total.inMilliseconds,
          ),
        );
        final shouldShow =
            completed ||
            (leadDuration == Duration.zero
                ? remaining == Duration.zero
                : remaining <= leadDuration);
        if (!shouldShow) return const SizedBox.shrink();

        final progress = completed || leadDuration == Duration.zero
            ? 1.0
            : (leadDuration.inMilliseconds - remaining.inMilliseconds) /
                  leadDuration.inMilliseconds;
        return PlayerCompletionAction(
          hasNext: hasNext,
          progress: progress,
          label: completed
              ? null
              : hasNext
              ? 'следующая серия'
              : 'вы досмотрели аниме',
          onPressed: hasNext ? onNext ?? () {} : onFinished,
        );
      },
    ),
  );
}

class _SeekRow extends StatelessWidget {
  const _SeekRow({
    required this.position,
    required this.preview,
    required this.onHoverChanged,
    required this.duration,
    required this.buffer,
    required this.dragPosition,
    required this.fallbackDuration,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
  });

  final ValueNotifier<Duration> position;
  final FramePreviewController? preview;
  final ValueChanged<bool> onHoverChanged;
  final ValueNotifier<Duration> duration;
  final ValueNotifier<Duration> buffer;
  final ValueNotifier<Duration?> dragPosition;
  final Duration fallbackDuration;
  final VoidCallback onSeekStart;
  final ValueChanged<Duration> onSeekChanged;
  final ValueChanged<Duration> onSeekEnd;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: position,
      builder: (context, current, _) {
        return ValueListenableBuilder<Duration>(
          valueListenable: duration,
          builder: (context, known, _) {
            return ValueListenableBuilder<Duration>(
              valueListenable: buffer,
              builder: (context, buffered, _) {
                return ValueListenableBuilder<Duration?>(
                  valueListenable: dragPosition,
                  builder: (context, dragging, _) {
                    final total = known > Duration.zero
                        ? known
                        : fallbackDuration;
                    final totalMs = total.inMilliseconds;
                    final shown = dragging ?? current;
                    final valueMs = totalMs <= 0
                        ? 0.0
                        : shown.inMilliseconds.clamp(0, totalMs).toDouble();
                    final bufferMs = totalMs <= 0
                        ? 0.0
                        : math
                              .max(buffered.inMilliseconds, valueMs.round())
                              .clamp(0, totalMs)
                              .toDouble();

                    final currentLabel = Text(
                      formatDuration(shown),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSoft,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    );
                    final seekBar = SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 14,
                        ),
                        secondaryActiveTrackColor: Colors.white.withValues(
                          alpha: 0.20,
                        ),
                      ),
                      child: PlayerSeekBar(
                        preview: preview,
                        onHoverChanged: onHoverChanged,
                        value: valueMs,
                        total: totalMs.toDouble(),
                        buffer: bufferMs,
                        onStart: (value) {
                          onSeekStart();
                          onSeekChanged(Duration(milliseconds: value.round()));
                        },
                        onChanged: (value) => onSeekChanged(
                          Duration(milliseconds: value.round()),
                        ),
                        onEnd: (value) =>
                            onSeekEnd(Duration(milliseconds: value.round())),
                      ),
                    );
                    final totalLabel = Text(
                      totalMs <= 0 ? '—:—' : formatDuration(total),
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    );
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final labelWidth = math.max(
                          52.0,
                          MediaQuery.textScalerOf(context).scale(10.5) * 7,
                        );
                        if (constraints.maxWidth < 480 ||
                            labelWidth * 2 > constraints.maxWidth * 0.35) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              seekBar,
                              Row(
                                children: [
                                  currentLabel,
                                  const Spacer(),
                                  totalLabel,
                                ],
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            SizedBox(width: labelWidth, child: currentLabel),
                            const SizedBox(width: 8),
                            Expanded(child: seekBar),
                            const SizedBox(width: 8),
                            SizedBox(width: labelWidth, child: totalLabel),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

class _SeekFeedback extends StatefulWidget {
  const _SeekFeedback({required this.feedback});

  final ValueListenable<_SeekFeedbackData?> feedback;

  @override
  State<_SeekFeedback> createState() => _SeekFeedbackState();
}

class _SeekFeedbackState extends State<_SeekFeedback> {
  _SeekFeedbackData? _data;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _data = widget.feedback.value;
    _visible = _data != null;
    widget.feedback.addListener(_sync);
  }

  @override
  void didUpdateWidget(_SeekFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.feedback != widget.feedback) {
      oldWidget.feedback.removeListener(_sync);
      widget.feedback.addListener(_sync);
      _sync();
    }
  }

  @override
  void dispose() {
    widget.feedback.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    final value = widget.feedback.value;
    if (value == null) {
      if (_visible) setState(() => _visible = false);
      return;
    }
    setState(() {
      _data = value;
      _visible = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return IgnorePointer(
      child: Align(
        alignment: Alignment.center,
        child: AnimatedOpacity(
          opacity: _visible && data != null ? 1 : 0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: AnimatedScale(
            scale: _visible ? 1 : 0.94,
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            child: data == null
                ? const SizedBox.shrink()
                : _SeekFeedbackCard(data: data),
          ),
        ),
      ),
    );
  }
}

class _SeekFeedbackCard extends StatelessWidget {
  const _SeekFeedbackCard({required this.data});

  final _SeekFeedbackData data;

  @override
  Widget build(BuildContext context) {
    final forward = data.delta >= Duration.zero;
    final seconds = (data.delta.inMilliseconds.abs() / 1000).round();
    final amount = seconds == 0 ? '0 с' : '${forward ? '+' : '−'}$seconds с';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 13, 20, 13),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.66),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(
            forward ? AppIcons.arrowRight : AppIcons.arrowLeft,
            size: 27,
            color: AppColors.accentBright,
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                amount,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  fontWeight: FontWeight.w600,
                  fontSize: 23,
                  letterSpacing: -0.5,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'к ${formatDuration(data.target)}',
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 11,
                  color: AppColors.textSoft,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CenterOverlay extends StatelessWidget {
  const _CenterOverlay({
    required this.playing,
    required this.buffering,
    required this.recovering,
    required this.completed,
    required this.controlsVisible,
    required this.onPlay,
    required this.onAlternativePlayer,
    required this.alternativePlayerLabel,
  });

  final bool playing;
  final bool buffering;
  final bool recovering;
  final bool completed;
  final bool controlsVisible;
  final Future<void> Function() onPlay;
  final VoidCallback? onAlternativePlayer;
  final String alternativePlayerLabel;

  @override
  Widget build(BuildContext context) {
    if (completed) return const SizedBox.shrink();

    if (buffering) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IgnorePointer(
              child: _BufferingBadge(
                label: recovering ? 'восстанавливаем видео' : 'загружаем видео',
              ),
            ),
            if (recovering && onAlternativePlayer != null) ...[
              const SizedBox(height: 12),
              GradientButton(
                label: alternativePlayerLabel,
                icon: AppIcons.playCircle,
                ghost: true,
                onTap: onAlternativePlayer,
                height: 40,
              ),
            ],
          ],
        ),
      );
    }

    if (!playing) {
      return Center(
        child: AnimatedOpacity(
          opacity: controlsVisible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: PlayerPlayButton(
            playing: false,
            onPressed: () => unawaited(onPlay()),
            big: true,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _BufferingBadge extends StatelessWidget {
  const _BufferingBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.accentBright,
            ),
          ),
          const SizedBox(width: 11),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: 12,
                color: AppColors.textSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerLoading extends StatelessWidget {
  const _PlayerLoading();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 34,
                  height: 34,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
                const SizedBox(height: 18),
                Text(
                  'загружаем серию',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w500,
                    fontSize: 13,
                    letterSpacing: -0.2,
                    color: AppColors.textSoft.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _qualityLabel(String quality) => switch (quality) {
  'auto' => 'авто',
  'embed' => 'embed',
  _ => '${quality}p',
};
