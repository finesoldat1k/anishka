import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';

/// Resolved URLs and discovered qualities for one playback session.
class PlaybackStreamCache {
  PlaybackStreamCache({
    this.ttl = const Duration(minutes: 10),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration ttl;
  final DateTime Function() _now;
  final Map<String, ({ResolvedStream stream, DateTime expiresAt})> _streams =
      {};
  final Map<String, Set<String>> _qualities = {};

  String _key(AnimeEpisode episode, String quality) =>
      '${episode.id}::$quality';

  ResolvedStream? find(AnimeEpisode episode, String quality) {
    final key = _key(episode, quality);
    final cached = _streams[key];
    if (cached == null) return null;
    if (!cached.expiresAt.isAfter(_now()) || cached.stream.isExpired) {
      _streams.remove(key);
      return null;
    }
    return cached.stream;
  }

  void remember(AnimeEpisode episode, ResolvedStream stream) {
    final labels = <String>{};
    void rememberVariant(ResolvedStream value) {
      final label = value.quality?.trim();
      if (label == null || label.isEmpty) return;
      labels.add(label);
      _streams[_key(episode, label)] = (
        stream: value,
        expiresAt: _now().add(ttl),
      );
    }

    rememberVariant(stream);
    for (final variant in stream.variants.values) {
      rememberVariant(variant);
    }
    if (labels.length > 1) _qualities[episode.id] = labels;
  }

  void invalidate(AnimeEpisode episode) {
    _streams.removeWhere((key, _) => key.startsWith('${episode.id}::'));
  }

  List<String> qualityOptions(AnimeEpisode episode) {
    final direct = [
      if (episode.hls1080 != null) '1080',
      if (episode.hls720 != null) '720',
      if (episode.hls480 != null) '480',
    ];
    if (direct.isNotEmpty) return direct;
    final discovered = _qualities[episode.id];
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
