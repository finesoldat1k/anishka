import 'package:anishka/data/storage/app_data_files_web.dart'
    if (dart.library.io) 'package:anishka/data/storage/app_data_files_native.dart'
    as platform;
import 'package:shared_preferences/shared_preferences.dart';

/// Small app-owned files. The browser uses persistent virtual files instead.
abstract interface class AppDataFiles {
  String get directory;
  bool get isVirtual;
  String pathFor(String name);
  Future<String?> read(String name, {int maxBytes = 8 * 1024 * 1024});
  Future<void> writeAtomic(String name, String contents);
  Future<void> delete(String name);
  Future<List<String>> listLibraryAnime();
  Future<List<String>> listThemes();
  Stream<void> watchThemes();
}

/// Native storage can also discover user-supplied directories. Package files
/// must be regular files directly inside a real directory (no symlinks).
abstract interface class SourcePackageFiles implements AppDataFiles {
  Future<List<String>> listSourcePackages();
  Stream<void> watchSourceFolder([String? folder]);
  Future<String?> readSourceFile(String folder, String filename);
  Future<bool> createSourcePackage(String folder, Map<String, String> contents);
  Future<void> removeEmptySourceFolder(String folder);
}

Future<AppDataFiles> openAppDataFiles(SharedPreferences preferences) =>
    platform.openAppDataFiles(preferences);
