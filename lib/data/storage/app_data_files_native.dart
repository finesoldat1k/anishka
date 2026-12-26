import 'dart:io';

import 'package:anishka/data/storage/app_data_files.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppDataFiles> openAppDataFiles(SharedPreferences _) async {
  final directory = await getApplicationSupportDirectory();
  return NativeAppDataFiles(directory.path);
}

class NativeAppDataFiles implements SourcePackageFiles {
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
  Future<List<String>> listLibraryAnime() async {
    final folder = Directory(pathFor('library/anime'));
    await folder.create(recursive: true);
    return (await folder.list(followLinks: false).toList())
        .whereType<File>()
        .map((file) => p.basename(file.path))
        .toList();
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

  Future<Directory> _sourceDirectory([String? folder]) async {
    final root = Directory(pathFor('sources'));
    if (await FileSystemEntity.type(root.path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      await root.create(recursive: true);
    }
    if (await FileSystemEntity.type(root.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw const FormatException('sources должна быть папкой без ссылок.');
    }
    if (folder == null) return root;
    final dir = Directory(pathFor('sources/$folder'));
    if (p.dirname(dir.path) != root.path ||
        await FileSystemEntity.type(dir.path, followLinks: false) !=
            FileSystemEntityType.directory) {
      throw const FormatException('некорректная папка пакета.');
    }
    return dir;
  }

  @override
  Future<List<String>> listSourcePackages() async {
    final root = await _sourceDirectory();
    return (await root.list(followLinks: false).toList())
        .whereType<Directory>()
        .map((dir) => p.basename(dir.path))
        .where((name) => !name.startsWith('.'))
        .toList()
      ..sort();
  }

  // Linux and Android need a watch per package. Forward cancellation to the
  // directory stream even when no new file event arrives after disposal.
  @override
  Stream<void> watchSourceFolder([String? folder]) async* {
    final dir = await _sourceDirectory(folder);
    yield* dir
        .watch()
        .where(
          (event) =>
              folder == null ||
              _isSourceFile(event.path) ||
              event is FileSystemMoveEvent && _isSourceFile(event.destination),
        )
        .map((_) {});
  }

  bool _isSourceFile(String? path) =>
      path != null &&
      (p.basename(path) == 'manifest.json' || p.extension(path) == '.js');

  @override
  Future<String?> readSourceFile(String folder, String filename) async {
    final dir = await _sourceDirectory(folder);
    final path = p.join(dir.path, filename);
    if (p.basename(path) != filename ||
        await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.file) {
      return null;
    }
    return read('sources/$folder/$filename', maxBytes: 256 * 1024);
  }

  @override
  Future<bool> createSourcePackage(
    String folder,
    Map<String, String> contents,
  ) async {
    final root = await _sourceDirectory();
    final target = pathFor('sources/$folder');
    if (p.dirname(target) != root.path ||
        await FileSystemEntity.type(target, followLinks: false) !=
            FileSystemEntityType.notFound) {
      return false;
    }
    // A crash midway through first launch must not publish half a package.
    final staging = await root.createTemp('.anishka-package-');
    try {
      for (final entry in contents.entries) {
        if (p.basename(entry.key) != entry.key) throw ArgumentError(entry.key);
        await File(p.join(staging.path, entry.key))
            .writeAsString(entry.value, flush: true);
      }
      await staging.rename(target);
      return true;
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  @override
  Future<void> removeEmptySourceFolder(String folder) async {
    final dir = await _sourceDirectory(folder);
    if (await dir.list(followLinks: false).isEmpty) await dir.delete();
  }
}
