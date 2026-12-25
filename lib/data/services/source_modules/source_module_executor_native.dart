import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';
import 'package:flutter_js/quickjs/ffi.dart' as quickjs;
import 'package:flutter_js/quickjs/quickjs_runtime2.dart';

SourceModuleExecutor createSourceModuleExecutor() =>
    const FlutterJsSourceModuleExecutor();

bool get supported => Platform.isLinux;

/// Executes every module in a disposable isolate.
///
/// QuickJS runs in a disposable isolate with a native heap cap and an
/// instruction interrupt deadline. Killing the isolate remains a final
/// safeguard for a promise that never settles or a native runtime failure.
class FlutterJsSourceModuleExecutor implements SourceModuleExecutor {
  const FlutterJsSourceModuleExecutor({
    this.executionTimeout = const Duration(seconds: 20),
    this.memoryLimitBytes = 64 * 1024 * 1024,
  });

  final Duration executionTimeout;
  final int memoryLimitBytes;

  @override
  Future<Object?> execute(
    SourceModule module,
    String operation,
    Map<String, dynamic> payload,
    SourceModuleHttpRequest request,
  ) async {
    if (!supported) {
      throw UnsupportedError('js-источники недоступны на этой платформе.');
    }
    if (executionTimeout <= Duration.zero) {
      throw ArgumentError.value(executionTimeout, 'executionTimeout');
    }
    if (memoryLimitBytes < 1024 * 1024 || memoryLimitBytes > 64 * 1024 * 1024) {
      throw ArgumentError.value(memoryLimitBytes, 'memoryLimitBytes');
    }
    final messages = ReceivePort();
    final result = Completer<Object?>();
    Isolate? isolate;
    SendPort? childPort;
    var closed = false;

    final subscription = messages.listen((dynamic message) {
      if (closed || message is! Map) return;
      switch (message['type']) {
        case 'ready':
          childPort = message['port'] as SendPort?;
        case 'http':
          final port = childPort;
          if (port == null) return;
          final id = message['id'];
          Future<Map<String, dynamic>>.sync(() => request(message['request']))
              .then(
                (value) => port.send({
                  'type': 'httpResult',
                  'id': id,
                  'ok': true,
                  'value': value,
                }),
                onError: (Object error, StackTrace _) => port.send({
                  'type': 'httpResult',
                  'id': id,
                  'ok': false,
                  'error': error.toString(),
                }),
              );
        case 'result':
          if (!result.isCompleted) result.complete(message['value']);
        case 'error':
          if (!result.isCompleted) {
            result.completeError(
              FormatException(
                message['error']?.toString() ??
                    'js-источник завершился с ошибкой.',
              ),
            );
          }
      }
    });

    try {
      final workerTimeoutMs = executionTimeout.inMilliseconds > 100
          ? executionTimeout.inMilliseconds - 100
          : executionTimeout.inMilliseconds;
      isolate = await Isolate.spawn(
        _sourceModuleIsolateEntry,
        <String, Object?>{
          'mainPort': messages.sendPort,
          'script': module.script,
          'operation': operation,
          'payload': payload,
          'timeoutMs': workerTimeoutMs,
          'memoryLimitBytes': memoryLimitBytes,
        },
        errorsAreFatal: false,
      );
      return await result.future.timeout(executionTimeout);
    } finally {
      closed = true;
      await subscription.cancel();
      messages.close();
      isolate?.kill(priority: Isolate.immediate);
    }
  }
}

Stopwatch? _interruptWatch;
int _interruptTimeoutMicros = 0;

@pragma('vm:entry-point')
int _interruptQuickJs(Pointer<quickjs.JSRuntime> _, Pointer<Void> _) {
  final watch = _interruptWatch;
  return watch != null && watch.elapsedMicroseconds >= _interruptTimeoutMicros
      ? 1
      : 0;
}

typedef _QuickJsInterruptNative = Int32 Function(
  Pointer<quickjs.JSRuntime>,
  Pointer<Void>,
);

void _setRuntimeLimits(int memoryBytes, int timeoutMs) {
  _interruptTimeoutMicros = timeoutMs * 1000;
  _interruptWatch = Stopwatch()..start();
  final runtime = quickjs.runtimeOpaques.keys.single;
  final environment = Platform.environment;
  final libraryPath = environment['FLUTTER_TEST'] == 'true'
      ? environment['LIBQUICKJSC_TEST_PATH'] ??
            environment['LIBQUICKJSC_PATH'] ??
            'libquickjs_c_bridge_plugin.so'
      : environment['LIBQUICKJSC_PATH'] ?? 'libquickjs_c_bridge_plugin.so';
  final library = DynamicLibrary.open(libraryPath);
  final setMemoryLimit = library
      .lookupFunction<
        Void Function(Pointer<quickjs.JSRuntime>, IntPtr),
        void Function(Pointer<quickjs.JSRuntime>, int)
      >('JS_SetMemoryLimit');
  setMemoryLimit(runtime, memoryBytes);
  final setInterruptHandler = library
      .lookupFunction<
        Void Function(
          Pointer<quickjs.JSRuntime>,
          Pointer<NativeFunction<_QuickJsInterruptNative>>,
          Pointer<Void>,
        ),
        void Function(
          Pointer<quickjs.JSRuntime>,
          Pointer<NativeFunction<_QuickJsInterruptNative>>,
          Pointer<Void>,
        )
      >('JS_SetInterruptHandler');
  setInterruptHandler(
    runtime,
    Pointer.fromFunction<_QuickJsInterruptNative>(_interruptQuickJs, 1),
    nullptr,
  );
}

Future<void> _sourceModuleIsolateEntry(Map<Object?, Object?> args) async {
  final mainPort = args['mainPort'] as SendPort;
  final commands = ReceivePort();
  final pending = <int, Completer<Map<String, dynamic>>>{};
  var requestId = 0;

  commands.listen((dynamic message) {
    if (message is! Map || message['type'] != 'httpResult') return;
    final id = message['id'];
    if (id is! int) return;
    final completer = pending.remove(id);
    if (completer == null || completer.isCompleted) return;
    if (message['ok'] == true && message['value'] is Map) {
      completer.complete(Map<String, dynamic>.from(message['value'] as Map));
    } else {
      completer.completeError(
        FormatException(
          message['error']?.toString() ?? 'http-запрос не выполнен.',
        ),
      );
    }
  });
  mainPort.send({'type': 'ready', 'port': commands.sendPort});

  Future<Map<String, dynamic>> request(Object? raw) {
    final id = requestId++;
    final completer = Completer<Map<String, dynamic>>();
    pending[id] = completer;
    mainPort.send({'type': 'http', 'id': id, 'request': raw});
    return completer.future;
  }

  QuickJsRuntime2? runtime;
  final completion = Completer<Object?>();
  try {
    final engine = QuickJsRuntime2(
      stackSize: 1024 * 1024,
      hostPromiseRejectionHandler: (_) {},
    );
    runtime = engine;
    engine.evaluate('true');
    _setRuntimeLimits(
      (args['memoryLimitBytes'] as int?) ?? 64 * 1024 * 1024,
      (args['timeoutMs'] as int?) ?? 19900,
    );
    engine.onMessage('sourceModuleHttp', (dynamic raw) => request(raw));
    engine.onMessage('sourceModuleResult', (dynamic raw) {
      if (completion.isCompleted) return;
      final message = raw is Map ? raw : const {};
      if (message['ok'] == true) {
        completion.complete(message['value']);
      } else {
        completion.completeError(
          FormatException(
            message['error']?.toString() ?? 'js-источник завершился с ошибкой.',
          ),
        );
      }
    });

    final loaded = engine.evaluate(_bootstrapSource(args['script'] as String));
    if (loaded.isError) {
      throw FormatException(
        'не удалось загрузить js-источник: ${loaded.stringResult}',
      );
    }
    final invoked = engine.evaluate(
      _invokeSource(
        args['operation'] as String,
        Map<String, dynamic>.from(args['payload'] as Map),
      ),
    );
    if (invoked.isError) {
      throw FormatException(
        'js-источник завершился с ошибкой: ${invoked.stringResult}',
      );
    }

    final timeoutMs = (args['timeoutMs'] as int?) ?? 20000;
    final deadline = DateTime.now().add(Duration(milliseconds: timeoutMs));
    while (!completion.isCompleted && DateTime.now().isBefore(deadline)) {
      engine.executePendingJob();
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    if (!completion.isCompleted) {
      throw TimeoutException('js-источник превысил время выполнения.');
    }
    mainPort.send({'type': 'result', 'value': await completion.future});
  } catch (error) {
    mainPort.send({'type': 'error', 'error': error.toString()});
  } finally {
    runtime?.dispose();
    _interruptWatch?.stop();
    _interruptWatch = null;
    commands.close();
  }
}

String _bootstrapSource(String script) =>
    '''
(function(__host) {
  "use strict";
  var api = Object.freeze({
    request: function(request) {
      if (request === null || typeof request !== "object") {
        return Promise.reject(new Error("request must be an object"));
      }
      return __host("sourceModuleHttp", JSON.stringify(request));
    }
  });
  globalThis.__anishkaComplete = function(message) {
    return __host("sourceModuleResult", message);
  };
  globalThis.fetch = undefined;
  globalThis.XMLHttpRequest = undefined;
  globalThis.WebSocket = undefined;
  globalThis.EventSource = undefined;
  globalThis.importScripts = undefined;
  globalThis.require = undefined;
  globalThis.process = undefined;
  globalThis.Deno = undefined;
  globalThis.Bun = undefined;
  globalThis.sendMessage = undefined;

  var module = { exports: {} };
  var exports = module.exports;
  globalThis.anishkaSource = undefined;
  globalThis.anishkaModule = undefined;

  $script

  var candidate = module.exports;
  if (globalThis.anishkaSource && typeof globalThis.anishkaSource === "object") {
    candidate = globalThis.anishkaSource;
  } else if (globalThis.anishkaModule && typeof globalThis.anishkaModule === "object") {
    candidate = globalThis.anishkaModule;
  }
  if (!candidate || typeof candidate !== "object") {
    throw new Error("module.exports must be an object");
  }
  globalThis.__anishkaInvoke = async function(operation, payload) {
    var fn = candidate[operation];
    if (typeof fn !== "function") return null;
    return await fn.call(candidate, payload);
  };
  return true;
})(globalThis.sendMessage);
''';

String _invokeSource(String operation, Map<String, dynamic> payload) =>
    '''
(function() {
  try {
    Promise.resolve(globalThis.__anishkaInvoke(
      ${jsonEncode(operation)},
      ${jsonEncode(payload)},
    )).then(function(value) {
      globalThis.__anishkaComplete(JSON.stringify({ ok: true, value: value }));
    }, function(error) {
      var message = error && error.stack ? String(error.stack) : String(error);
      globalThis.__anishkaComplete(JSON.stringify({ ok: false, error: message }));
    });
  } catch (error) {
    var message = error && error.stack ? String(error.stack) : String(error);
    globalThis.__anishkaComplete(JSON.stringify({ ok: false, error: message }));
  }
  return true;
})()
''';
