import 'package:anishka/data/services/source_modules/source_module.dart';

import 'package:anishka/data/services/source_modules/source_module_executor_stub.dart'
    if (dart.library.io) 'source_module_executor_native.dart'
    as platform;

typedef SourceModuleHttpRequest = Future<Map<String, dynamic>> Function(
  Object? request,
);

/// Executes one operation in a fresh, restricted JavaScript runtime.
abstract interface class SourceModuleExecutor {
  Future<Object?> execute(
    SourceModule module,
    String operation,
    Map<String, dynamic> payload,
    SourceModuleHttpRequest request,
  );
}

SourceModuleExecutor createSourceModuleExecutor() =>
    platform.createSourceModuleExecutor();

Future<void> initializeSourceModuleRuntime() => platform.initializeRuntime();

bool get sourceModuleRuntimeSupported => platform.supported;
