import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/services/playback/frame_preview_stream.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final episode = AnimeEpisode.fromJson({'id': '1', 'ordinal': 1});
  const playback = ResolvedStream(
    url: 'https://cdn.example/1080.m3u8',
    quality: '1080',
    kind: StreamKind.hls,
    headers: {'Referer': 'https://player.example/'},
  );
  const fresh480 = ResolvedStream(
    url: 'https://cdn.example/fresh-480.mp4?token=signed%2Bvalue',
    quality: '480',
    kind: StreamKind.mp4,
    headers: {'Referer': 'https://fresh-player.example/'},
  );
  const fresh720 = ResolvedStream(
    url: 'https://cdn.example/fresh-720.m3u8',
    quality: '720',
    kind: StreamKind.hls,
    headers: {'Referer': 'https://fresh-player.example/'},
  );

  test('a fresh resolved rendition keeps its URL and required headers', () {
    final staleEpisode = episode.copyWith(
      hls480: 'https://old-cdn.example/480.mp4?expires=1000000000',
      streamHeaders: const {'Referer': 'https://old-player.example/'},
    );
    final preview = selectFramePreviewStream(
      staleEpisode,
      playback.copyWith(variants: {'480': fresh480, '720': fresh720}),
    );

    expect(preview.url, fresh480.url);
    expect(preview.headers, fresh480.headers);
    expect(preview.kind, StreamKind.mp4);
    expect(preview.quality, '480');
  });

  test('fresh resolved renditions take precedence over older direct URLs', () {
    final olderEpisode = episode.copyWith(
      hls480: 'https://old-cdn.example/480.mp4',
      streamHeaders: const {'Referer': 'https://old-player.example/'},
    );
    final preview = selectFramePreviewStream(
      olderEpisode,
      playback.copyWith(variants: {'720': fresh720}),
    );

    expect(preview.url, fresh720.url);
    expect(preview.headers, fresh720.headers);
    expect(preview.kind, fresh720.kind);
    expect(preview.quality, '720');
  });

  for (final selected in [fresh480, fresh720]) {
    test(
      'active ${selected.quality} playback keeps its freshly resolved URL',
      () {
        final olderEpisode = episode.copyWith(
          hls480: 'https://old-cdn.example/480.mp4',
          hls720: 'https://old-cdn.example/720.mp4',
          streamHeaders: const {'Referer': 'https://old-player.example/'},
        );
        final preview = selectFramePreviewStream(olderEpisode, selected);

        expect(preview.url, selected.url);
        expect(preview.headers, selected.headers);
        expect(preview.kind, selected.kind);
        expect(preview.quality, selected.quality);
      },
    );
  }

  for (final badUrl in [
    '<html>unavailable</html>',
    'https://cdn.example/480.m3u8?expires=1000000000',
  ]) {
    test(
      'an unusable resolved rendition does not hide a valid preview: $badUrl',
      () {
        final preview = selectFramePreviewStream(
          episode,
          playback.copyWith(
            variants: {
              '480': ResolvedStream(url: badUrl, quality: '480'),
              '720': fresh720,
            },
          ),
        );

        expect(preview.url, fresh720.url);
        expect(preview.headers, fresh720.headers);
      },
    );
  }

  test('a direct rendition keeps its own headers and format', () {
    final direct = episode.copyWith(
      hls480: fresh480.url,
      streamHeaders: fresh480.headers,
    );
    final preview = selectFramePreviewStream(direct, playback);

    expect(preview.url, fresh480.url);
    expect(preview.headers, fresh480.headers);
    expect(preview.kind, StreamKind.mp4);
    expect(preview.quality, '480');
  });

  test('an empty direct rendition does not hide a valid smaller stream', () {
    final direct = episode.copyWith(
      hls480: '  ',
      hls720: fresh720.url,
      streamHeaders: fresh720.headers,
    );
    final preview = selectFramePreviewStream(direct, playback);

    expect(preview.url, fresh720.url);
    expect(preview.headers, fresh720.headers);
    expect(preview.quality, '720');
  });

  test('an expired direct rendition does not hide a valid smaller stream', () {
    final stale = episode.copyWith(
      hls480: 'https://cdn.example/480.mp4?expires=1000000000',
      hls720: fresh720.url,
      streamHeaders: fresh720.headers,
    );
    final preview = selectFramePreviewStream(stale, playback);

    expect(preview.url, fresh720.url);
    expect(preview.headers, fresh720.headers);
    expect(preview.quality, '720');
  });

  test(
    'the playback stream is used when all smaller renditions are unusable',
    () {
      final stale = episode.copyWith(
        hls480: 'https://cdn.example/480.mp4?expires=1000000000',
        hls720: '<html>unavailable</html>',
      );
      final preview = selectFramePreviewStream(
        stale,
        playback.copyWith(
          variants: {
            '480': const ResolvedStream(
              url: 'https://cdn.example/480.mp4?expires=1000000000',
            ),
            '720': const ResolvedStream(url: '<html>unavailable</html>'),
          },
        ),
      );

      expect(preview.url, playback.url);
      expect(preview.headers, playback.headers);
      expect(preview.quality, '1080');
    },
  );
}
