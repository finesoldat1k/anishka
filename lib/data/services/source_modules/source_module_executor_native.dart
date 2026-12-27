import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;
import 'package:path/path.dart' as p;

SourceModuleExecutor createSourceModuleExecutor() =>
    const QuickJsSourceModuleExecutor();

String? _worker = _desktopWorker();

String? _desktopWorker() {
  if (!Platform.isLinux && !Platform.isWindows) return null;
  final directory = File(Platform.resolvedExecutable).parent.path;
  final path = Platform.isWindows
      ? p.join(directory, 'anishka_source_worker.exe')
      : p.join(directory, 'lib', 'anishka_source_worker');
  return File(path).existsSync() ? path : null;
}

// Android's executable directory is assigned at install time and changes on
// upgrade. Resolve it before AppServices builds its provider registry.
Future<void> initializeRuntime() async {
  if (!Platform.isAndroid) return;
  try {
    _worker = await const MethodChannel('anishka/sources')
        .invokeMethod<String>('workerPath');
  } on MissingPluginException {
    _worker = null;
  } on PlatformException {
    _worker = null;
  }
}

bool get supported =>
    _worker != null ||
    ((Platform.isLinux || Platform.isWindows) &&
        Platform.environment['FLUTTER_TEST'] == 'true');

// One page can start all eight libraries. Repeated navigation must not spawn
// unbounded processes or prevent a foreground playback request from starting.
final _lookups = _WorkerSlots(8);
final _playback = _WorkerSlots(2);

class _WorkerSlots {
  _WorkerSlots(this._available);

  int _available;
  final _waiting = Queue<Completer<void>>();

  Future<void> acquire(Duration timeout) async {
    if (_available > 0) {
      _available--;
      return;
    }
    final waiter = Completer<void>();
    _waiting.add(waiter);
    try {
      await waiter.future.timeout(timeout);
    } on TimeoutException {
      _waiting.remove(waiter);
      rethrow;
    }
  }

  void release() {
    if (_waiting.isEmpty) {
      _available++;
    } else {
      _waiting.removeFirst().complete();
    }
  }
}

/// Each operation owns one process with a fresh, restricted QuickJS
/// runtime. The player and the VM never load QuickJS into their address space.
class QuickJsSourceModuleExecutor implements SourceModuleExecutor {
  const QuickJsSourceModuleExecutor({
    this.executionTimeout = const Duration(seconds: 20),
    this.memoryLimitBytes = 64 * 1024 * 1024,
    this.workerPath,
  });

  final Duration executionTimeout;
  final int memoryLimitBytes;
  final String? workerPath;

  @override
  Future<Object?> execute(
    SourceModule module,
    String operation,
    Map<String, dynamic> payload,
    SourceModuleHttpRequest request,
  ) async {
    final executable = workerPath ?? _worker;
    if (!supported || executable == null) {
      throw UnsupportedError('js-источники недоступны на этой платформе.');
    }
    if (executionTimeout <= Duration.zero) {
      throw ArgumentError.value(executionTimeout, 'executionTimeout');
    }
    if (memoryLimitBytes < 1024 * 1024 || memoryLimitBytes > 64 * 1024 * 1024) {
      throw ArgumentError.value(memoryLimitBytes, 'memoryLimitBytes');
    }

    final slots = operation == 'resolveStream' ? _playback : _lookups;
    final watch = Stopwatch()..start();
    await slots.acquire(executionTimeout);
    try {
      final remaining = executionTimeout - watch.elapsed;
      if (remaining <= Duration.zero) {
        throw TimeoutException('истекло время ожидания js-источника.');
      }
      final process = await Process.start(
        executable,
        ['$memoryLimitBytes', '${remaining.inSeconds + 2}'],
        includeParentEnvironment: false,
        // Dart 3.14.3 omits the second NUL for an empty Windows environment,
        // so CreateProcessW can reject it (dart-lang/sdk@bbdbfc61).
        environment: {
          if (Platform.isWindows)
            'SystemRoot': Platform.environment['SystemRoot'] ?? r'C:\Windows',
        },
      );
      process.stderr.drain<void>().ignore();
      // A worker can exit while an HTTP response is still being written.
      process.stdin.done.ignore();
      var exited = false;
      final exit = process.exitCode.then((code) {
        exited = true;
        return code;
      });
      try {
        return await _exchange(
          process,
          _bootstrapSource(module.script, operation, payload),
          request,
        ).timeout(executionTimeout - watch.elapsed);
      } finally {
        if (!exited) {
          process.kill(
            Platform.isWindows ? ProcessSignal.sigterm : ProcessSignal.sigkill,
          );
        }
        process.stdin.close().ignore();
        await exit;
      }
    } finally {
      slots.release();
    }
  }

  Future<Object?> _exchange(
    Process process,
    String bootstrap,
    SourceModuleHttpRequest request,
  ) async {
    _writeFrame(process.stdin, utf8.encode(bootstrap));
    var requests = 0;
    await for (final line
        in process.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (line.length < 2) break;
      final raw = line.substring(1);
      final message = raw.length < 64 * 1024
          ? jsonDecode(raw)
          : await Isolate.run(() => jsonDecode(raw));
      if (message is! Map) break;
      if (line.startsWith('=')) {
        if (await process.exitCode != 0) {
          throw const FormatException('ошибка завершения js-источника.');
        }
        if (message['ok'] == true) return message['value'];
        throw FormatException(
          message['error']?.toString() ?? 'ошибка js-источника.',
        );
      }
      if (!line.startsWith('?') || ++requests > 64) break;
      Map<String, dynamic> reply;
      try {
        reply = {'ok': true, 'value': await request(message)};
      } catch (error) {
        reply = {'ok': false, 'error': error.toString()};
      }
      final value = reply['value'];
      final text = value is Map ? value['text'] : null;
      _writeFrame(
        process.stdin,
        text is String && text.length >= 64 * 1024
            ? await Isolate.run(() => _encodeReply(reply))
            : _encodeReply(reply),
      );
    }
    throw const FormatException('js-источник завершился без результата.');
  }
}

void _writeFrame(IOSink sink, Uint8List bytes) {
  final header = ByteData(4)..setUint32(0, bytes.length, Endian.little);
  sink.add(header.buffer.asUint8List());
  sink.add(bytes);
}

Uint8List _encodeReply(Map<String, dynamic> reply) =>
    utf8.encode(jsonEncode(reply));

// The worker drains QuickJS jobs before asking for the next message. There are
// no timers or native functions available to the script. Pending requests are
// serviced in order, including when the module uses Promise.all.
String _bootstrapSource(
  String script,
  String operation,
  Map<String, dynamic> payload,
) =>
    '''
(function() {
  "use strict";
  const stringify = JSON.stringify;
  const parse = JSON.parse;
  const pending = [];
  let result;
  const api = Object.freeze({
    request(request) {
      return new Promise((resolve, reject) => {
        if (!request || typeof request !== 'object') throw new Error('invalid request');
        pending.push({ message: '?' + stringify(request), resolve, reject });
      });
    }
  });

  async function discover(source, input) {
    const queries = input.queries.slice(0, 3);
    const byId = typeof source.findByShikimoriId === 'function';
    if (!byId && typeof source.search !== 'function') return [];
    if (byId && !queries.length) queries.push('');
    for (const query of queries) {
      const found = byId
        ? await source.findByShikimoriId({shikimoriId: input.shikimoriId, nameHint: query})
        : await source.search({query});
      const rows = Array.isArray(found) ? found : found?.sources;
      if (!Array.isArray(rows)) continue;
      const sources = [];
      for (let row of rows.slice(0, 100)) {
        if (!row?.episodes?.length && row?.id != null && typeof source.getSource === 'function') {
          try { row = await source.getSource({sourceId: String(row.id)}); }
          catch (_) { continue; }
        }
        if (row?.episodes?.length) sources.push(row);
      }
      if (sources.length) return sources;
    }
    return [];
  }

  async function invoke(operation, input) {
    const module = { exports: {} };
    const load = new Function('module', 'exports', 'api', ${jsonEncode('"use strict";\n$script')});
    load(module, module.exports, api);
    const source = globalThis.anishkaSource ?? globalThis.anishkaModule ?? module.exports;
    if (!source || typeof source !== 'object') throw new Error('invalid module.exports');
    if (typeof source[operation] === 'function') return source[operation](input);
    if (operation === 'findSources') return discover(source, input);
    return null;
  }

  invoke(${jsonEncode(operation)}, ${jsonEncode(payload)})
    .then(value => { result = '=' + stringify({ok: true, value}); })
    .catch(error => { result = '=' + stringify({ok: false, error: String(error).slice(0, 1024)}); });

  return function(reply) {
    if (reply === undefined) {
      if (result !== undefined) return result;
      if (pending.length) return pending[0].message;
      throw new Error('unresolved promise');
    }
    const request = pending.shift();
    const response = parse(reply);
    if (response.ok) request.resolve(response.value);
    else request.reject(new Error(response.error));
  };
})();
''';
