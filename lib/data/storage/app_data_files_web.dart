import 'dart:convert';

import 'package:anishka/data/storage/app_data_files.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppDataFiles> openAppDataFiles(SharedPreferences preferences) async =>
    BrowserAppDataFiles(preferences);

class BrowserAppDataFiles implements AppDataFiles {
  BrowserAppDataFiles(this.preferences);
  final SharedPreferences preferences;
  static const _prefix = 'anishka.files.';

  @override
  String get directory => 'хранилище браузера';
  @override
  bool get isVirtual => true;
  @override
  String pathFor(String name) => '$directory/$name';

  @override
  Future<String?> read(String name, {int maxBytes = 8 * 1024 * 1024}) async {
    final text = preferences.getString('$_prefix$name');
    if (text != null && utf8.encode(text).length > maxBytes) {
      throw FormatException('Файл «$name» превышает допустимый размер.');
    }
    return text;
  }

  @override
  Future<void> writeAtomic(String name, String contents) async {
    if (!await preferences.setString('$_prefix$name', contents)) {
      throw StateError('Не удалось сохранить файл «$name».');
    }
  }

  @override
  Future<void> delete(String name) async {
    if (!await preferences.remove('$_prefix$name')) {
      throw StateError('Не удалось удалить файл «$name».');
    }
  }

  @override
  Future<List<String>> listLibraryAnime() async {
    const prefix = '${_prefix}library/anime/';
    return preferences
        .getKeys()
        .where((key) => key.startsWith(prefix))
        .map((key) => key.substring(prefix.length))
        .toList();
  }

  @override
  Future<List<String>> listThemes() async =>
      preferences
          .getKeys()
          .where(
            (key) =>
                key.startsWith('${_prefix}themes/') && key.endsWith('.css'),
          )
          .map((key) => key.substring(_prefix.length))
          .toList()
        ..sort();

  @override
  Stream<void> watchThemes() => const Stream.empty();
}
