import 'dart:io';

import 'package:anishka/data/storage/app_data_files.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppDataFiles> openAppDataFiles(SharedPreferences _) async {
  final directory = await getApplicationSupportDirectory();
  return NativeAppDataFiles(directory.path);
}

class NativeAppDataFiles implements AppDataFiles {
  NativeAppDataFiles(this.directory);

  @override
  final String directory;
  @override
  bool get isVirtual => false;

  @override
  String pathFor(String name) {
    final path = p.normalize(p.join(directory, name));
    if (!p.isWithin(directory, path)) {
      throw ArgumentError.value(name, 'name', 'Путь вне каталога приложения.');
    }
    return path;
  }

  @override
  Future<String?> read(String name, {int maxBytes = 8 * 1024 * 1024}) async {
    final file = File(pathFor(name));
    if (!await file.exists()) return null;
    if (await file.length() > maxBytes) {
      throw FormatException('Файл «$name» превышает допустимый размер.');
    }
    return file.readAsString();
  }

  @override
  Future<void> writeAtomic(String name, String contents) async {
    final file = File(pathFor(name));
    await file.parent.create(recursive: true);
    // Stage each write independently on the target filesystem.
    final staging = await file.parent.createTemp('.anishka-write-');
    final temporary = File(p.join(staging.path, 'contents'));
    try {
      await temporary.writeAsString(contents, flush: true);
      await temporary.rename(file.path);
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  @override
  Future<void> delete(String name) async {
    final file = File(pathFor(name));
    if (await file.exists()) await file.delete();
  }

  @override
  Future<List<String>> listThemes() async {
    final folder = Directory(pathFor('themes'));
    await folder.create(recursive: true);
    return (await folder.list(followLinks: false).toList())
        .whereType<File>()
        .where((file) => p.extension(file.path).toLowerCase() == '.css')
        .map((file) => 'themes/${p.basename(file.path)}')
        .toList()
      ..sort();
  }

  @override
  Stream<void> watchThemes() => Directory(pathFor('themes'))
      .watch()
      .where(
        (event) =>
            p.extension(event.path).toLowerCase() == '.css' ||
            (event is FileSystemMoveEvent &&
                event.destination != null &&
                p.extension(event.destination!).toLowerCase() == '.css'),
      )
      .map((_) {});
}
