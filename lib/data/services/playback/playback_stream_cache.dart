import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';

typedef _EpisodeKey = ({
  String id,
  int ordinal,
  String? resolverSource,
  String? resolverId,
});

/// Resolved URLs and discovered qualities for one playback session.
class PlaybackStreamCache {
  PlaybackStreamCache({
    this.ttl = const Duration(minutes: 10),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration ttl;
  final DateTime Function() _now;
  final Map<
    (_EpisodeKey, String),
    ({ResolvedStream stream, DateTime expiresAt})
  >
  _streams = {};
  final Map<_EpisodeKey, Set<String>> _qualities = {};

  // Providers can reuse IDs across episode ordinals or resolver endpoints.
  _EpisodeKey _episodeKey(AnimeEpisode episode) => (
    id: episode.id,
    ordinal: episode.ordinal,
    resolverSource: episode.resolverSource,
    resolverId: episode.resolverId,
  );

  ResolvedStream? find(AnimeEpisode episode, String quality) {
    final key = (_episodeKey(episode), quality);
    final cached = _streams[key];
    if (cached == null) return null;
    if (!cached.expiresAt.isAfter(_now()) || cached.stream.isExpired) {
      _streams.remove(key);
      return null;
    }
    return cached.stream;
  }

  void remember(AnimeEpisode episode, ResolvedStream stream) {
    final episodeKey = _episodeKey(episode);
    final snapshot = stream.immutableSnapshot();
    final labels = <String>{};
    void rememberVariant(ResolvedStream value) {
      if (!value.isPlayable || value.isExpired) return;
      final label = value.quality?.trim();
      if (label == null || label.isEmpty) return;
      labels.add(label);
      _streams[(episodeKey, label)] = (
        stream: value,
        expiresAt: _now().add(ttl),
      );
    }

    rememberVariant(snapshot);
    for (final variant in snapshot.variants.values) {
      rememberVariant(variant);
    }
    if (labels.length > 1) {
      _qualities[episodeKey] = labels;
    } else if (labels.isNotEmpty) {
      (_qualities[episodeKey] ??= <String>{}).addAll(labels);
    }
  }

  void invalidate(AnimeEpisode episode) {
    final episodeKey = _episodeKey(episode);
    _streams.removeWhere((key, _) => key.$1 == episodeKey);
    _qualities.remove(episodeKey);
  }

  List<String> qualityOptions(AnimeEpisode episode) {
    final direct = [
      if (episode.hlsForQuality('1080') != null) '1080',
      if (episode.hlsForQuality('720') != null) '720',
      if (episode.hlsForQuality('480') != null) '480',
    ];
    if (direct.isNotEmpty) return direct;
    final discovered = _qualities[_episodeKey(episode)];
    if (discovered != null && discovered.isNotEmpty) {
      return discovered.toList()..sort(
        (a, b) => (int.tryParse(b) ?? 0).compareTo(int.tryParse(a) ?? 0),
      );
    }
    return episode.streamUrl != null || episode.canResolve ? ['auto'] : direct;
  }

  List<String> menuOptions(AnimeEpisode episode) {
    final options = qualityOptions(episode);
    if (options.isEmpty || options.contains('auto')) return options;
    return ['auto', ...options];
  }
}
