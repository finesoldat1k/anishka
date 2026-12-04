import 'dart:io';

import 'package:anishka/data/storage/app_data_files_native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late NativeAppDataFiles files;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('anishka-files-test-');
    files = NativeAppDataFiles(directory.path);
  });
  tearDown(() => directory.delete(recursive: true));

  test(
    'concurrent atomic writes publish a complete payload and clean up',
    () async {
      final payloads = [
        for (var index = 0; index < 8; index++)
          List.filled(4096, 'payload-$index\n').join(),
      ];

      await Future.wait([
        for (final payload in payloads)
          files.writeAtomic('config.json', payload),
      ]);

      expect(await files.read('config.json'), isIn(payloads));
      expect((await directory.list().toList()).map((entry) => entry.path), [
        files.pathFor('config.json'),
      ]);
    },
  );

  test('a failed atomic write cleans up and allows a later retry', () async {
    final target = Directory(files.pathFor('config.json'));
    await target.create();

    await expectLater(
      files.writeAtomic('config.json', 'rejected'),
      throwsA(isA<FileSystemException>()),
    );

    expect(await target.exists(), isTrue);
    expect((await directory.list().toList()).map((entry) => entry.path), [
      target.path,
    ]);
    await target.delete();
    await files.writeAtomic('config.json', 'retried');
    expect(await files.read('config.json'), 'retried');
    expect((await directory.list().toList()).map((entry) => entry.path), [
      files.pathFor('config.json'),
    ]);
  });
}
