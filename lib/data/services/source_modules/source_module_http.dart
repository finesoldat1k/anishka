import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/utils/json_utils.dart';
import 'package:anishka/utils/windows1251.dart';
import 'package:http/http.dart' as http;

const _maxRequestBodyBytes = 512 * 1024;
const _maxResponseBytes = 2 * 1024 * 1024;
const _maxRedirects = 4;

/// JSON-safe response exposed to a source script.
class SourceModuleHttpResponse {
  const SourceModuleHttpResponse({
    required this.status,
    required this.url,
    required this.headers,
    required this.text,
  });

  final int status;
  final String url;
  final Map<String, String> headers;
  final String text;

  Map<String, dynamic> toJson() => {
    'status': status,
    'url': url,
    'headers': headers,
    'text': text,
  };
}

/// Serializes requests for one module and applies a small global throttle.
class SourceModuleRateLimiter {
  Future<void> _tail = Future.value();
  final _sinceLastRequest = Stopwatch();

  Future<T> schedule<T>(Future<T> Function() action) {
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    return () async {
      try {
        await previous;
        if (_sinceLastRequest.isRunning) {
          final remaining =
              const Duration(milliseconds: 100) - _sinceLastRequest.elapsed;
          if (remaining > Duration.zero) await Future<void>.delayed(remaining);
        }
        _sinceLastRequest
          ..reset()
          ..start();
        return await action();
      } finally {
        if (!done.isCompleted) done.complete();
      }
    }();
  }
}

/// The only network capability given to a JavaScript source module.
class SourceModuleHttpClient {
  SourceModuleHttpClient({
    required this.module,
    required this.rateLimiter,
    this.requestLimit = 12,
    http.Client Function()? clientFactory,
  }) : _clientFactory = clientFactory ?? http.Client.new;

  final SourceModule module;
  final SourceModuleRateLimiter rateLimiter;
  final int requestLimit;
  final http.Client Function() _clientFactory;
  int _requestCount = 0;
  bool _closed = false;
  http.Client? _client;

  /// Release the transport on worker exit, including timeouts while a request
  /// is in flight. A queued request must not start after that point either.
  void close() {
    _closed = true;
    _client?.close();
    _client = null;
  }

  void _checkOpen() {
    if (_closed) throw StateError('операция js-источника завершена.');
  }

  Future<Map<String, dynamic>> request(Object? raw) async {
    _checkOpen();
    _requestCount++;
    if (_requestCount > requestLimit) {
      throw const FormatException('js-источник превысил лимит http-запросов.');
    }
    final request = _parseRequest(raw);
    final response = await rateLimiter.schedule(() => _send(request));
    return response.toJson();
  }

  _ModuleRequest _parseRequest(Object? raw) {
    final json = asMap(raw);
    final urlText = asString(json['url']) ?? '';
    final uri = Uri.tryParse(urlText);
    if (urlText.length > 8192 || uri == null || !_isAllowedUri(uri)) {
      throw const FormatException('js-источник запросил запрещённый url.');
    }
    final method = (asString(json['method']) ?? 'GET').toUpperCase();
    if (!const {
      'GET',
      'POST',
      'PUT',
      'PATCH',
      'DELETE',
      'HEAD',
    }.contains(method)) {
      throw const FormatException(
        'js-источник запросил запрещённый http-метод.',
      );
    }
    final headers = _parseHeaders(json['headers']);
    final body = asString(json['body']);
    if (body != null && utf8.encode(body).length > _maxRequestBodyBytes) {
      throw const FormatException(
        'тело http-запроса js-источника слишком велико.',
      );
    }
    return _ModuleRequest(
      method: method,
      uri: uri,
      headers: headers,
      body: body,
      timeout: Duration(
        milliseconds: (asInt(json['timeoutMs']) ?? 8000).clamp(250, 8000),
      ),
    );
  }

  Map<String, String> _parseHeaders(Object? raw) {
    final values = asStringMap(raw);
    if (values.length > 40) {
      throw const FormatException(
        'js-источник передал слишком много заголовков.',
      );
    }
    final result = <String, String>{};
    for (final entry in values.entries) {
      final name = entry.key.trim().toLowerCase();
      final value = entry.value.trim();
      if (name.length > 100 ||
          !RegExp(r'^[a-z0-9!#$%&*+.^_`|~-]+$').hasMatch(name) ||
          value.contains('\r') ||
          value.contains('\n') ||
          value.length > 4096 ||
          const {
            'host',
            'content-length',
            'transfer-encoding',
            'connection',
            'cookie',
            'authorization',
          }.contains(name)) {
        throw FormatException('заголовок js-источника запрещён: ${entry.key}');
      }
      result[name] = value;
    }
    result.putIfAbsent(
      'user-agent',
      () => 'anishka-source-module/${module.id}',
    );
    result.putIfAbsent('accept', () => '*/*');
    return result;
  }

  bool _isAllowedUri(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443 && uri.hasPort) {
      return false;
    }
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    return module.hosts.any((allowed) {
      final normalized = allowed.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
      return host == normalized || host.endsWith('.$normalized');
    });
  }

  Future<SourceModuleHttpResponse> _send(_ModuleRequest request) async {
    _checkOpen();
    // Reuse connections for the duration of one lookup (e.g. episode lists).
    final client = _client ??= _clientFactory();
    try {
      return await _followRedirects(request, client).timeout(request.timeout);
    } catch (_) {
      _client?.close();
      _client = null;
      rethrow;
    }
  }

  Future<SourceModuleHttpResponse> _followRedirects(
    _ModuleRequest request,
    http.Client client,
  ) async {
    var uri = request.uri;
    var method = request.method;
    var body = request.body;
    var headers = Map<String, String>.of(request.headers);
    for (var redirect = 0; ; redirect++) {
      _checkOpen();
      if (!identical(_client, client)) {
        throw TimeoutException('http-запрос прерван.');
      }
      if (!_isAllowedUri(uri)) {
        throw const FormatException('http-переход js-источника запрещён.');
      }
      final outgoing = http.Request(method, uri)
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers.addAll(headers);
      if (body != null && method != 'GET' && method != 'HEAD') {
        outgoing.body = body;
      }
      final response = await client.send(outgoing);
      final bytes = await _readBounded(response);
      final location = response.headers['location'];
      if (response.isRedirect && location != null && location.isNotEmpty) {
        if (redirect >= _maxRedirects) {
          throw const FormatException(
            'http-переход js-источника слишком длинный.',
          );
        }
        final nextUri = uri.resolve(location);
        if (nextUri.origin != uri.origin) {
          headers = {
            'user-agent': request.headers['user-agent']!,
            'accept': request.headers['accept']!,
          };
        }
        uri = nextUri;
        if (response.statusCode == 303 ||
            ((response.statusCode == 301 || response.statusCode == 302) &&
                method != 'GET' &&
                method != 'HEAD')) {
          method = 'GET';
          body = null;
        }
        continue;
      }
      return SourceModuleHttpResponse(
        status: response.statusCode,
        url: uri.toString(),
        headers: Map.unmodifiable(response.headers),
        text: _decodeText(response.headers, bytes),
      );
    }
  }

  Future<List<int>> _readBounded(http.StreamedResponse response) async {
    final declared = int.tryParse(response.headers['content-length'] ?? '');
    if (declared != null && declared > _maxResponseBytes) {
      throw const FormatException('ответ js-источника превышает 2 мб.');
    }
    final builder = BytesBuilder(copy: false);
    var length = 0;
    await for (final chunk in response.stream) {
      length += chunk.length;
      if (length > _maxResponseBytes) {
        throw const FormatException('ответ js-источника превышает 2 мб.');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  String _decodeText(Map<String, String> headers, List<int> bytes) {
    final declaration =
        '${headers['content-type'] ?? ''} '
                '${latin1.decode(bytes.take(2048).toList(), allowInvalid: true)}'
            .toLowerCase();
    if (declaration.contains('windows-1251') ||
        declaration.contains('cp1251')) {
      return const Windows1251Codec(allowInvalid: true).decode(bytes);
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return const Windows1251Codec(allowInvalid: true).decode(bytes);
    }
  }
}

class _ModuleRequest {
  const _ModuleRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.body,
    required this.timeout,
  });

  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
  final Duration timeout;
}
