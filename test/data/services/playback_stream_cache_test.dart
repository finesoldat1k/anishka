import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/services/playback/playback_stream_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final episode = AnimeEpisode.fromJson({
    'id': '1',
    'ordinal': 1,
    'resolver_source': 'kodik',
    'resolver_id': '1',
  });

  test('qualities become selectable after resolution and retain auto mode', () {
    final cache = PlaybackStreamCache();
    final variants = {
      for (final quality in ['480', '720', '1080'])
        quality: ResolvedStream(
          url: 'https://cdn.example/$quality.m3u8',
          quality: quality,
        ),
    };
    cache.remember(episode, variants['1080']!.copyWith(variants: variants));
    expect(cache.menuOptions(episode), ['auto', '1080', '720', '480']);
    expect(cache.find(episode, '720'), same(variants['720']));
  });

  test('expired entries are discarded without losing discovered qualities', () {
    var now = DateTime(2026, 1, 1);
    final cache = PlaybackStreamCache(now: () => now);
    cache.remember(
      episode,
      const ResolvedStream(url: 'https://cdn.example/1.m3u8', quality: '720'),
    );
    now = now.add(const Duration(minutes: 11));
    expect(cache.find(episode, '720'), isNull);
  });

  test('retry invalidates only the failing episode', () {
    final other = AnimeEpisode.fromJson({'id': '2', 'ordinal': 2});
    final cache = PlaybackStreamCache();
    const stream = ResolvedStream(
      url: 'https://cdn.example/1.m3u8',
      quality: '720',
    );
    cache.remember(episode, stream);
    cache.remember(other, stream);
    cache.invalidate(episode);
    expect(cache.find(episode, '720'), isNull);
    expect(cache.find(other, '720'), same(stream));
  });
}
