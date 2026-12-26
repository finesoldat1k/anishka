import 'dart:ffi';
import 'dart:io';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor_native.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/source_module_runtime.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpQuickJs();

  test(
    'a worker killed during evaluation cannot take down the player',
    () async {
      final directory = await Directory.systemTemp.createTemp('anishka-exit-');
      addTearDown(() => directory.delete(recursive: true));
      final worker = File('${directory.path}/worker');
      await worker.writeAsString(r'''#!/bin/sh
read -r first_line
kill -KILL $$
''');
      expect((await Process.run('chmod', ['+x', worker.path])).exitCode, 0);
      final module = SourceModule(
        id: 'crash',
        displayName: 'crash',
        version: '1',
        hosts: const ['example.org'],
        script: 'module.exports = {search() {return "ready";}};',
      );
      final broken = QuickJsSourceModuleExecutor(workerPath: worker.path);
      Future<Map<String, dynamic>> offline(Object? _) async =>
          throw StateError('unexpected HTTP');
      await expectLater(
        broken
            .execute(module, 'search', const {}, offline)
            .timeout(const Duration(seconds: 3)),
        throwsFormatException,
      );
      expect(
        await runtimeExecutor().execute(module, 'search', const {}, offline),
        'ready',
      );
    },
    skip: !Platform.isLinux || skipQuickJs != false,
  );

  test(
    'QuickJS does not bind its allocator to symbols loaded by the player',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'anishka-symbols-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/libcollision.so';
      final compile = await Process.run('cc', [
        '-shared',
        '-fPIC',
        'test/fixtures/quickjs_symbol_collision.c',
        '-o',
        path,
      ]);
      expect(
        compile.exitCode,
        0,
        reason: '${compile.stdout}\n${compile.stderr}',
      );

      final process = DynamicLibrary.process();
      final open = process
          .lookupFunction<
            Pointer<Void> Function(Pointer<Utf8>, Int32),
            Pointer<Void> Function(Pointer<Utf8>, int)
          >('dlopen');
      final close = process
          .lookupFunction<
            Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('dlclose');
      // RTLD_NOW | RTLD_GLOBAL models the player's globally loaded dependency.
      final handle = using(
        (arena) => open(path.toNativeUtf8(allocator: arena), 0x2 | 0x100),
      );
      expect(handle, isNot(nullptr));
      addTearDown(() => close(handle));
      final playerAllocator = process.lookup<Void>('js_malloc');

      final module = SourceModule(
        id: 'collision',
        displayName: 'collision',
        version: '1',
        hosts: const ['example.org'],
        script: '''
          module.exports = {
            async findSources(input) {
              const reply = await api.request({url: 'https://example.org'});
              return [{id: input.shikimoriId, title: reply.text}];
            }
          };
        ''',
      );
      final executor = runtimeExecutor();
      final results = await Future.wait([
        for (var id = 1; id <= 8; id++)
          executor.execute(
            module,
            'findSources',
            {'shikimoriId': id},
            (_) async => {
              'status': 200,
              'url': 'https://example.org',
              'headers': <String, String>{},
              'text': 'ok',
            },
          ),
      ]);
      expect(process.lookup<Void>('js_malloc'), playerAllocator);
      for (var index = 0; index < results.length; index++) {
        expect(results[index], [
          {'id': index + 1, 'title': 'ok'},
        ]);
      }
    },
    skip: !Platform.isLinux || skipQuickJs != false,
  );
}
