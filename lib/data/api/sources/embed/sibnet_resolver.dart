import 'package:anishka/data/api/sources/embed/embed_http.dart';
import 'package:anishka/data/api/sources/embed/embed_resolver.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:dio/dio.dart';

/// Resolves Sibnet embeds (`video.sibnet.ru/shell.php?...`) into MP4.
class SibnetResolver implements EmbedResolver {
  SibnetResolver({Dio? dio}) : _dio = dio ?? createEmbedDio();

  final Dio _dio;

  @override
  String get id => 'sibnet';

  @override
  bool canResolve(String url) => isSibnetUrl(url);

  static bool isSibnetUrl(String url) {
    final uri = Uri.tryParse(absoluteUrl(url) ?? '');
    if (uri == null || !['http', 'https'].contains(uri.scheme)) return false;
    final host = uri.host.toLowerCase();
    return host == 'sibnet.ru' || host.endsWith('.sibnet.ru');
  }

  @override
  Future<ResolvedStream?> resolve(String url, {String quality = 'auto'}) async {
    if (!canResolve(url)) return null;
    final pageUrl = absoluteUrl(url)!;
    try {
      final response = await _dio.get<String>(
        pageUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: {'Referer': pageUrl},
        ),
      );
      final body = response.data ?? '';
      if (body.isEmpty || response.statusCode != 200) return null;

      final path = parseVideoPath(body);
      if (path == null) return null;
      final absolute = absoluteUrl(path, base: 'https://video.sibnet.ru');
      if (absolute == null) return null;

      return ResolvedStream(
        url: absolute,
        kind: StreamKind.mp4,
        headers: {'Referer': pageUrl, 'User-Agent': embedUserAgent},
      );
    } catch (_) {
      return null;
    }
  }

  /// Extract the `/v/....mp4` path from a Sibnet player page.
  ///
  /// Exposed for tests.
  static String? parseVideoPath(String html) {
    final body = unescapeHtml(html.replaceAll(r'\/', '/'));
    final patterns = [
      RegExp(r'''["'](/v/[^"']+)["']'''),
      RegExp(
        r'''(?:src|file)\s*[:=]\s*["']((?:https?:)?//[^"']+?\.mp4(?:\?[^"']*)?)["']''',
      ),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(body);
      if (match != null) {
        final value = match.group(1)!;
        return value;
      }
    }
    return null;
  }
}
