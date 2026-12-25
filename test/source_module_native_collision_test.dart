import 'dart:ffi';
import 'dart:io';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor_native.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'QuickJS does not bind its allocator to symbols loaded by the player',
    () async {
      final directory = await Directory.systemTemp.createTemp('anishka-symbols-');
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/libcollision.so';
      final compile = await Process.run('cc', [
        '-shared',
        '-fPIC',
        'test/fixtures/quickjs_symbol_collision.c',
        '-o',
        path,
      ]);
      expect(compile.exitCode, 0, reason: '${compile.stdout}\n${compile.stderr}');

      final process = DynamicLibrary.process();
      final open = process.lookupFunction<
        Pointer<Void> Function(Pointer<Utf8>, Int32),
        Pointer<Void> Function(Pointer<Utf8>, int)
      >('dlopen');
      final close = process.lookupFunction<
        Int32 Function(Pointer<Void>),
        int Function(Pointer<Void>)
      >('dlclose');
      final name = path.toNativeUtf8();
      // RTLD_NOW | RTLD_GLOBAL models the player's globally loaded dependency.
      final handle = open(name, 0x2 | 0x100);
      calloc.free(name);
      expect(handle, isNot(nullptr));
      addTearDown(() => close(handle));
      expect(process.providesSymbol('js_malloc'), isTrue);

      final module = SourceModule(
        id: 'collision',
        displayName: 'collision',
        version: '1',
        hosts: const ['example.org'],
        script: '''
          module.exports = {
            async search(input) {
              const reply = await api.request({url: 'https://example.org'});
              return [{id: input.query, title: reply.text}];
            }
          };
        ''',
      );
      const executor = FlutterJsSourceModuleExecutor(
        executionTimeout: Duration(seconds: 5),
      );
      final results = await Future.wait([
        for (var index = 0; index < 8; index++)
          executor.execute(module, 'search', {'query': '$index'}, (_) async => {
            'status': 200,
            'url': 'https://example.org',
            'headers': <String, String>{},
            'text': 'ok',
          }),
      ]);
      for (var index = 0; index < results.length; index++) {
        expect(results[index], [
          {'id': '$index', 'title': 'ok'},
        ]);
      }
    },
    skip: !Platform.isLinux || Platform.environment['LIBQUICKJSC_TEST_PATH'] == null
        ? 'requires Linux and the built quickjs test library'
        : false,
  );
}
