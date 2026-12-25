import 'dart:async';

import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/app_sheet.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:anishka/ui/core/widgets/embed_frame.dart';
import 'package:anishka/ui/player/view_models/player_view_model.dart';
import 'package:anishka/ui/player/widgets/episode_picker_sheet.dart';
import 'package:anishka/ui/player/widgets/player_bottom_bar.dart';
import 'package:anishka/ui/player/widgets/player_completion.dart';
import 'package:anishka/ui/player/widgets/player_control_panel.dart';
import 'package:anishka/ui/player/widgets/player_embed_scaffold.dart';
import 'package:anishka/ui/player/widgets/player_quality_panel.dart';
import 'package:anishka/ui/player/widgets/player_seek_feedback.dart';
import 'package:anishka/ui/player/widgets/player_settings_panel.dart';
import 'package:anishka/ui/player/widgets/player_shortcuts.dart';
import 'package:anishka/ui/player/widgets/player_speed_panel.dart';
import 'package:anishka/ui/player/widgets/player_status_overlay.dart';
import 'package:anishka/ui/player/widgets/player_top_bar.dart';
import 'package:anishka/ui/player/widgets/player_tracks_panel.dart';
import 'package:anishka/ui/player/widgets/player_viewport.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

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
  static const _seekStep = Duration(seconds: 10);
  late final PlayerViewModel _model;
  late final PlaybackSettingsStore _playbackSettings;
  final _focusNode = FocusNode(debugLabel: 'player', skipTraversal: true);
  bool _immersive = false;
  int _focusRequest = 0;

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _playbackSettings = context.read<PlaybackSettingsStore>();
    _model = PlayerViewModel(
      repository: context.read<AppServices>().repository,
      library: context.read<LibraryStore>(),
      settings: _playbackSettings,
      releaseId: widget.releaseId,
      episodeOrdinal: widget.episodeOrdinal,
      source: widget.source,
      embedSupported: EmbedFrame.isEmbedSupported,
    )..addListener(_onModelChanged);
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_onPlayerFocusChanged);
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
      if (!mounted || _model.leaving) return;
      _focusNode.requestFocus();
      unawaited(_model.load());
    });
  }

  void _onModelChanged() {
    if (!mounted || _focusRequest == _model.focusRequest) return;
    _focusRequest = _model.focusRequest;
    _focusNode.requestFocus();
  }

  void _onPlayerFocusChanged() {
    if (!mounted) return;
    final traditional =
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    _model.setControlsFocused(
      _focusNode.hasFocus && !_focusNode.hasPrimaryFocus && traditional,
    );
    if (_focusNode.hasFocus && traditional) _model.revealControls();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _model.pauseForBackground();
    } else if (state == AppLifecycleState.resumed) {
      _model.resumeFromBackground();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_onPlayerFocusChanged);
    _model.dispose();
    _focusNode.dispose();
    if (_isMobile) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
      unawaited(
        SystemChrome.setPreferredOrientations(DeviceOrientation.values),
      );
    }
    super.dispose();
  }

  void _handleDoubleTap(Offset position) {
    final width = context.size?.width ?? MediaQuery.sizeOf(context).width;
    final leftSide = position.dx < width / 2;
    unawaited(_model.seekRelative(leftSide ? -_seekStep : _seekStep));
  }

  Future<void> _openEpisodePicker() async {
    final release = _model.release;
    final voice = _model.voice;
    if (release == null || voice == null) return;
    _model.openMenu();

    final selected = await showEpisodePickerSheet(
      context,
      episodes: release.episodes,
      voiceTitle: voice.title,
      voiceLogoUrl: voice.logoUrl,
      voiceSource: voice.source,
      currentOrdinal: _model.episode?.ordinal,
      watchedEpisodes: _model.watchedEpisodes,
    );
    if (!mounted) return;
    _model.closeMenu();
    _focusNode.requestFocus();
    if (selected == null) return;
    if (selected.ordinal == _model.episode?.ordinal) {
      return;
    }
    await _model.playEpisode(selected);
  }

  Future<void> _openPlaybackSettings() async {
    _model.openMenu();

    await showAppSheet<void>(
      context,
      title: 'настройки плеера',
      icon: AppIcons.gear,
      builder: (context) => PlayerSettingsPanel(
        settings: _playbackSettings,
        tracksPanel: _model.tracks == null
            ? null
            : PlayerTracksPanel(controller: _model.tracks!),
        onChanged: () => unawaited(_model.applyPlaybackProperties()),
      ),
    );
    if (!mounted) return;
    _model.closeMenu();
    _focusNode.requestFocus();
  }

  Future<void> _openSpeedMenu() async {
    _model.openMenu();
    await showAppSheet<void>(
      context,
      title: 'скорость воспроизведения',
      icon: AppIcons.speedometer,
      subtitle: 'обычная скорость — 1×',
      builder: (context) => PlayerSpeedPanel(
        rate: _model.rate,
        onChanged: (value) => unawaited(_model.setRate(value)),
      ),
    );
    if (!mounted) return;
    _model.closeMenu();
    _focusNode.requestFocus();
  }

  Future<void> _openQualityMenu() async {
    final episode = _model.episode;
    if (episode == null) return;
    _model.openMenu();
    final options = _model.qualityMenuOptions(episode);
    await showAppSheet<void>(
      context,
      title: 'качество видео',
      icon: AppIcons.highDefinition,
      subtitle: 'выбор сохраняется для следующих серий',
      builder: (context) => PlayerQualityPanel(
        value: _model.displayQuality,
        options: options,
        onChanged: (quality) {
          Navigator.of(context).pop();
          unawaited(_model.selectQuality(quality));
        },
      ),
    );
    if (!mounted) return;
    _model.closeMenu();
    _focusNode.requestFocus();
  }

  Future<void> _openTracksMenu() async {
    final tracks = _model.tracks;
    if (tracks == null || _model.isEmbedPlayback) return;
    _model.openMenu();
    await showAppSheet<void>(
      context,
      title: 'аудио и субтитры',
      icon: AppIcons.subtitles,
      subtitle: 'выбор языка сохраняется для следующих серий',
      builder: (context) => PlayerTracksPanel(controller: tracks),
    );
    if (!mounted) return;
    _model.closeMenu();
    _focusNode.requestFocus();
  }

  Future<void> _toggleImmersive() async {
    if (!_isMobile) return;
    final next = !_immersive;
    setState(() => _immersive = next);
    await SystemChrome.setEnabledSystemUIMode(
      next ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    _model.revealControls();
  }

  void _goBack() {
    if (_model.leaving) return;
    _model.prepareToLeave();
    final source = widget.source;
    final shikimoriId =
        source?.shikimoriAnime.id ?? _model.release?.shikimoriId ?? 0;
    final voiceId = _model.voice?.id ?? source?.voiceover.id ?? widget.voiceId;
    if (shikimoriId <= 0 || voiceId == null) {
      context.go(shikimoriId > 0 ? '/anime/shikimori/$shikimoriId' : '/');
      return;
    }
    final ordinal = _model.episode?.ordinal ?? widget.episodeOrdinal;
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
                  release: _model.release ?? source.release,
                  voiceover: _model.voice ?? source.voiceover,
                  sourceType: source.sourceType,
                ),
              ],
            ),
    );
  }

  bool _dismissOpenMenu() {
    if (!_model.menuOpen) return false;
    Navigator.of(context).maybePop();
    _model.closeMenu();
    _focusNode.requestFocus();
    return true;
  }

  Future<void> _openExternal() async {
    final url = _model.episode?.embedUrl;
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
        _model.prepareToLeave();
      } else {
        _goBack();
      }
    },
    child: child,
  );

  Widget _playerGestures() => PlayerSurfaceGestures(
    mobile: _isMobile,
    controlsVisible: _model.controlsVisible,
    onSurfaceTap: _dismissOpenMenu,
    onReveal: _model.revealControls,
    onTogglePlay: () => unawaited(_model.togglePlay()),
    onDoubleTap: _handleDoubleTap,
    onSeekStart: (_) => _model.startSeekGesture(),
    onSeekUpdate: (details, width) =>
        _model.updateSeekGesture(details.delta.dx, width),
    onSeekEnd: (_) => _model.endSeekGesture(),
    onSeekCancel: _model.cancelSeekGesture,
  );

  Widget _playerHeader(
    AnimeRelease? release,
    AnimeEpisode? episode,
    bool compact,
  ) => PlayerTopBar(
    voice: _model.voice,
    onBack: _goBack,
    onActivity: _model.revealControls,
    visible: _model.controlsVisible,
    compact: compact,
    title: release?.displayTitle ?? '',
    episodeLabel: episode == null
        ? ''
        : '${episode.displayName} · ${_model.voice?.title ?? 'озвучка'}',
    quality: _model.displayQuality,
    qualities: episode == null || _model.isEmbedPlayback
        ? const []
        : _model.qualityMenuOptions(episode),
    onQuality: () => unawaited(_openQualityMenu()),
    onEpisodes: _openEpisodePicker,
    onSettings: () => unawaited(_openPlaybackSettings()),
    onTracks: () => unawaited(_openTracksMenu()),
  );

  Widget _playerControls(AnimeEpisode? episode, bool compact) =>
      PlayerBottomBar(
        onActivity: _model.revealControls,
        visible: _model.controlsVisible,
        preview: _model.preview,
        onHoverChanged: _model.setSeekBarHovered,
        compact: compact,
        playing: _model.openingStream || _model.recovering
            ? _model.shouldPlay
            : _model.playing,
        completed: _model.completed,
        onFinished: _goBack,
        leadDuration: _playbackSettings.episodeActionLeadDuration,
        hasPrevious: _model.previousEpisode != null,
        hasNext: _model.nextEpisode != null,
        volume: _model.volume,
        rate: _model.rate,
        immersive: _immersive,
        showImmersive: _isMobile,
        position: _model.position,
        duration: _model.duration,
        buffer: _model.buffer,
        dragPosition: _model.dragPosition,
        fallbackDuration: episode?.duration ?? Duration.zero,
        onTogglePlay: _model.togglePlay,
        onPrevious: _model.previousEpisode == null ? null : _model.playPrevious,
        onNext: _model.nextEpisode == null ? null : _model.playNext,
        onSeekBack: () => _model.seekRelative(-_seekStep),
        onSeekForward: () => _model.seekRelative(_seekStep),
        skipDuration: _playbackSettings.skipDuration,
        onSkip: _model.skipOpening,
        onVolume: (value) => unawaited(_model.setVolume(value)),
        onToggleMute: _model.toggleMute,
        onRate: () => unawaited(_openSpeedMenu()),
        onImmersive: _toggleImmersive,
        onSeekStart: _model.startTimelineSeek,
        onSeekChanged: _model.updateTimelineSeek,
        onSeekEnd: _model.endTimelineSeek,
      );

  Widget? _episodeEndAction(AnimeEpisode? episode, bool compact) {
    if (_model.controlsVisible) return null;
    return Positioned(
      right: compact ? 14 : 26,
      bottom: compact ? 124 : 112,
      child: PlayerEpisodeEndAction(
        position: _model.position,
        duration: _model.duration,
        fallbackDuration: episode?.duration ?? Duration.zero,
        leadDuration: _playbackSettings.episodeActionLeadDuration,
        completed: _model.completed,
        hasNext: _model.nextEpisode != null,
        onNext: _model.playNext,
        onFinished: _goBack,
      ),
    );
  }

  Widget _playerStatus(AnimeEpisode? episode) => PlayerStatusOverlay(
    playing: _model.playing,
    buffering: _model.buffering || _model.openingStream || _model.recovering,
    recovering: _model.recovering,
    completed: _model.completed,
    controlsVisible: _model.controlsVisible,
    onPlay: _model.togglePlay,
    onAlternativePlayer: episode?.embedUrl?.isNotEmpty == true
        ? () {
            if (_model.canEmbed(episode!) && _model.voice != null) {
              unawaited(_model.startEmbed(episode, _model.voice!));
            } else {
              unawaited(_openExternal());
            }
          }
        : null,
    alternativePlayerLabel: EmbedFrame.isEmbedSupported
        ? 'встроенный плеер'
        : 'открыть в браузере',
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) {
      final release = _model.release;
      return DiscordActivityScope(
        activity: release == null
            ? null
            : DiscordActivity.playback(
                title: release.displayTitle,
                posterUrl:
                    widget.source?.shikimoriAnime.posterUrl ??
                    release.posterUrl,
                episode: _model.episode?.ordinal,
                voice: _model.voice?.title,
                paused: !_model.shouldPlay,
                buffering:
                    _model.buffering ||
                    _model.openingStream ||
                    _model.recovering,
                completed: _model.completed,
                embed: _model.isEmbedPlayback,
              ),
        child: _buildPage(context),
      );
    },
  );

  Widget _buildPage(BuildContext context) {
    Theme.of(context);
    final release = _model.release;
    final episode = _model.episode;
    final controller = _model.controller;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 900 || MediaQuery.sizeOf(context).height < 500;

    if (_model.isEmbedPlayback && !_model.loadingRelease) {
      final embedEpisode = episode!;
      return _guardPlayerRoute(
        PlayerEmbedScaffold(
          title: release?.displayTitle ?? '',
          voice: _model.voice,
          episodeLabel:
              '${embedEpisode.displayName} · ${_model.voice?.title ?? 'озвучка'}',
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
        body: PlayerShortcuts(
          focusNode: _focusNode,
          onActivity: _model.revealControls,
          onBack: _goBack,
          onDismissMenu: _dismissOpenMenu,
          onTogglePlay: () => unawaited(_model.togglePlay()),
          onSeekBack: () => unawaited(_model.seekRelative(-_seekStep)),
          onSeekForward: () => unawaited(_model.seekRelative(_seekStep)),
          onVolumeStep: (step) =>
              unawaited(_model.setVolume(_model.volume + step)),
          onToggleMute: () => unawaited(_model.toggleMute()),
          onImmersive: () => unawaited(_toggleImmersive()),
          onSkip: () => unawaited(_model.skipOpening()),
          onNext: _model.playNext,
          onPrevious: _model.playPrevious,
          child: PlayerViewport(
            controller: controller,
            loading: _model.loadingRelease,
            controlsVisible: _model.controlsVisible,
            onActivity: _model.revealControls,
            onBack: _goBack,
            gestures: _playerGestures(),
            header: _playerHeader(release, episode, compact),
            controls: _playerControls(episode, compact),
            episodeAction: _episodeEndAction(episode, compact),
            status: _playerStatus(episode),
            feedback: PlayerSeekFeedback(feedback: _model.seekFeedback),
          ),
        ),
      ),
    );
  }
}
