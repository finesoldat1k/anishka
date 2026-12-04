import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/translation.dart';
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
    expect(cache.find(episode, '720')?.url, variants['720']!.url);
    expect(cache.find(episode, '720'), isNot(same(variants['720'])));
  });

  test('a single resolved quality becomes selectable', () {
    final cache = PlaybackStreamCache();
    cache.remember(
      episode,
      const ResolvedStream(url: 'https://cdn.example/720.m3u8', quality: '720'),
    );

    expect(cache.menuOptions(episode), ['auto', '720']);
  });

  test('empty direct URLs are unavailable and do not hide lower qualities', () {
    final directEpisode =
        AnimeEpisode.fromJson({'id': 'empty-url', 'ordinal': 1}).copyWith(
          hls1080: '',
          hls720: '  ',
          hls480: 'https://cdn.example/480.m3u8',
        );
    final cache = PlaybackStreamCache();

    expect(directEpisode.streamUrl, 'https://cdn.example/480.m3u8');
    expect(directEpisode.hlsForQuality('1080'), isNull);
    expect(directEpisode.hlsForQuality('720'), isNull);
    expect(cache.menuOptions(directEpisode), ['auto', '480']);
  });

  test('a later single resolution retains previously discovered qualities', () {
    final cache = PlaybackStreamCache();
    final variants = {
      for (final quality in ['480', '720', '1080'])
        quality: ResolvedStream(
          url: 'https://cdn.example/$quality.m3u8',
          quality: quality,
        ),
    };
    cache.remember(episode, variants['1080']!.copyWith(variants: variants));
    cache.remember(episode, variants['720']!);

    expect(cache.menuOptions(episode), ['auto', '1080', '720', '480']);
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

  test('retry invalidates only the failing episode and its quality list', () {
    final other = AnimeEpisode.fromJson({'id': '2', 'ordinal': 2});
    final cache = PlaybackStreamCache();
    const variant = ResolvedStream(
      url: 'https://cdn.example/720.m3u8',
      quality: '720',
    );
    final variants = {
      '480': const ResolvedStream(
        url: 'https://cdn.example/480.m3u8',
        quality: '480',
      ),
      '720': variant,
    };
    cache.remember(episode, variant.copyWith(variants: variants));
    cache.remember(other, variant);

    cache.invalidate(episode);

    expect(cache.find(episode, '720'), isNull);
    expect(cache.menuOptions(episode), ['auto']);
    expect(cache.find(other, '720')?.url, variant.url);
    expect(cache.menuOptions(other), ['auto', '720']);
  });

  test('retry does not invalidate episode IDs sharing a string prefix', () {
    final overlapping = AnimeEpisode.fromJson({
      'id': '1::720',
      'ordinal': 2,
      'resolver_source': 'kodik',
      'resolver_id': '2',
    });
    final cache = PlaybackStreamCache();
    cache.remember(
      episode,
      const ResolvedStream(url: 'https://cdn.example/720.m3u8', quality: '720'),
    );
    cache.remember(
      overlapping,
      const ResolvedStream(url: 'https://cdn.example/480.m3u8', quality: '480'),
    );

    cache.invalidate(episode);

    expect(cache.find(episode, '720'), isNull);
    expect(cache.find(overlapping, '480')?.url, 'https://cdn.example/480.m3u8');
    expect(cache.menuOptions(overlapping), ['auto', '480']);
  });

  test('cached stream snapshots do not retain resolver-owned collections', () {
    final cache = PlaybackStreamCache();
    final headers = {'Referer': 'https://cdn.example/before'};
    final subtitleHeaders = {'Authorization': 'before'};
    final subtitles = [
      SubtitleSource(
        url: 'https://cdn.example/subtitles.vtt',
        title: 'Субтитры',
        headers: subtitleHeaders,
      ),
    ];
    final stream = ResolvedStream(
      url: 'https://cdn.example/720.m3u8',
      quality: '720',
      headers: headers,
      subtitles: subtitles,
    );

    cache.remember(episode, stream);
    headers['Referer'] = 'https://cdn.example/after';
    subtitleHeaders['Authorization'] = 'after';
    subtitles.clear();
    final cached = cache.find(episode, '720')!;

    expect(cached.headers['Referer'], 'https://cdn.example/before');
    expect(cached.subtitles.single.headers['Authorization'], 'before');
    expect(() => cached.headers.clear(), throwsUnsupportedError);
    expect(() => cached.subtitles.clear(), throwsUnsupportedError);
    expect(
      () => cached.subtitles.single.headers.clear(),
      throwsUnsupportedError,
    );
  });
}
