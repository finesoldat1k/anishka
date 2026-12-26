import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';

SourceModuleExecutor createSourceModuleExecutor() =>
    const _UnsupportedSourceModuleExecutor();

bool get supported => false;

Future<void> initializeRuntime() async {}

class _UnsupportedSourceModuleExecutor implements SourceModuleExecutor {
  const _UnsupportedSourceModuleExecutor();

  @override
  Future<Object?> execute(
    SourceModule module,
    String operation,
    Map<String, dynamic> payload,
    SourceModuleHttpRequest request,
  ) => Future<Object?>.error(
    UnsupportedError('js-источники недоступны на этой платформе.'),
  );
}
