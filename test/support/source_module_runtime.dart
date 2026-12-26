import 'dart:io';

import 'package:anishka/data/services/source_modules/source_module_executor_native.dart';
import 'package:flutter_test/flutter_test.dart';

final _worker = Platform.environment['ANISHKA_SOURCE_WORKER'];
final Object skipQuickJs =
    Platform.isAndroid ||
        ((Platform.isLinux || Platform.isWindows) && _worker != null)
    ? false
    : 'requires the bundled worker (set ANISHKA_SOURCE_WORKER)';

// Exercise the installed Android worker or the exact desktop release artifact.
void setUpQuickJs() {
  if (skipQuickJs != false) return;
  setUpAll(() async {
    await initializeRuntime();
    expect(supported, isTrue, reason: 'Source worker unavailable');
    if (!Platform.isAndroid) {
      expect(File(_worker!).existsSync(), isTrue, reason: _worker);
    }
  });
}

QuickJsSourceModuleExecutor runtimeExecutor({
  Duration executionTimeout = const Duration(seconds: 5),
  int memoryLimitBytes = 64 * 1024 * 1024,
}) => QuickJsSourceModuleExecutor(
  workerPath: _worker,
  executionTimeout: executionTimeout,
  memoryLimitBytes: memoryLimitBytes,
);
