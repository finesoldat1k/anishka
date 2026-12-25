import 'dart:io';

import 'package:anishka/data/services/source_modules/source_module_executor_native.dart';
import 'package:flutter_test/flutter_test.dart';

final _library = Platform.environment['LIBQUICKJSC_TEST_PATH'];
final Object skipQuickJs = Platform.isLinux && _library != null
    ? false
    : 'requires Linux and the built quickjs test library';
late final String _worker;

// CI exercises the worker from the actual release bundle. A standalone
// flutter_js library (e.g. from the pub cache) also works for local tests.
void setUpQuickJs() {
  if (skipQuickJs != false) return;
  setUpAll(() async {
    final library = File(_library!).absolute;
    final bundled = File('${library.parent.path}/anishka_source_worker');
    if (bundled.existsSync()) {
      _worker = bundled.path;
      return;
    }
    final directory = await Directory.systemTemp.createTemp('anishka-worker-');
    addTearDown(() => directory.delete(recursive: true));
    _worker = '${directory.path}/anishka_source_worker';
    final build = await Process.run('cc', [
      '-Wall',
      '-Werror',
      'linux/source_worker.c',
      library.path,
      '-Wl,-rpath,${library.parent.path}',
      '-o',
      _worker,
    ]);
    expect(build.exitCode, 0, reason: '${build.stdout}\n${build.stderr}');
  });
}

FlutterJsSourceModuleExecutor runtimeExecutor({
  Duration executionTimeout = const Duration(seconds: 5),
  int memoryLimitBytes = 64 * 1024 * 1024,
}) => FlutterJsSourceModuleExecutor(
  workerPath: _worker,
  executionTimeout: executionTimeout,
  memoryLimitBytes: memoryLimitBytes,
);
