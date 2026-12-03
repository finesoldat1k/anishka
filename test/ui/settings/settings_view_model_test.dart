import 'dart:async';

import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/services/text_file_service.dart';
import 'package:anishka/data/storage/app_backup_service.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/settings/models/backup_import_mode.dart';
import 'package:anishka/ui/settings/view_models/settings_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SettingsViewModel model;
  late _Files files;
  late _Services services;
  late _Backup backup;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final library = LibraryStore(prefs);
    final settings = AppSettingsStore(prefs);
    final playback = PlaybackSettingsStore(prefs);
    services = _Services(prefs: prefs);
    files = _Files();
    backup = _Backup(
      library: library,
      appearance: settings,
      playback: playback,
      services: services,
    );
    model = SettingsViewModel(
      services: services,
      settings: settings,
      backup: backup,
      files: files,
    );
    addTearDown(library.dispose);
    addTearDown(settings.dispose);
    addTearDown(playback.dispose);
    addTearDown(services.dispose);
    addTearDown(model.dispose);
  });

  test('repeated export is ignored until the file dialog completes', () async {
    files.saved = Completer<bool>();
    final first = model.exportBackup();
    await model.exportBackup();
    expect(files.writes, 1);
    expect(model.transferringData, isTrue);
    files.saved!.complete(false);
    await first;
    expect(model.transferringData, isFalse);
    expect(model.takeNotice(), isNull);
  });

  test('cancelled replacement never mutates the library', () async {
    files.next = TextFile(name: 'backup.json', contents: backup.exportJson());
    await model.importBackup(
      chooseMode: (_) async => BackupImportMode.replace,
      confirmReplace: () async => false,
    );
    expect(backup.imports, 0);
    expect(model.transferringData, isFalse);
    expect(model.takeNotice(), isNull);
  });

  test(
    'file errors release busy state and publish a readable notice',
    () async {
      files.error = const FormatException('некорректный файл');
      await model.exportTheme();
      expect(model.transferringTheme, isFalse);
      expect(model.takeNotice(), 'некорректный файл');
    },
  );

  test('cache clear coalesces clicks and refreshes cache stats', () async {
    services.clearResult = Completer<void>();
    final first = model.clearCache();
    await model.clearCache();
    expect(services.clears, 1);
    services.clearResult!.complete();
    await first;
    expect(model.clearing, isFalse);
    expect(model.loadingStats, isFalse);
    expect(model.takeNotice(), 'кэш очищен');
  });
}

class _Services extends AppServices {
  _Services({required super.prefs});
  Completer<void>? clearResult;
  int clears = 0;

  @override
  Future<void> clearCache() async {
    clears++;
    await clearResult?.future;
  }

  @override
  Future<CacheStats> cacheStats() async => CacheStats.empty;
}

class _Backup extends AppBackupService {
  _Backup({
    required super.library,
    required super.appearance,
    required super.playback,
    required super.services,
  });
  int imports = 0;

  @override
  Future<void> importJson(
    BackupPreview preview, {
    required bool replaceLibrary,
  }) async {
    imports++;
  }
}

class _Files extends TextFileService {
  Completer<bool>? saved;
  Object? error;
  TextFile? next;
  int writes = 0;

  @override
  Future<TextFile?> pick({
    required String title,
    required List<String> extensions,
    required int maxBytes,
    required String tooLargeMessage,
  }) async => next;

  @override
  Future<bool> save({
    required String title,
    required String name,
    required String contents,
    required String mimeType,
    int? maxBytes,
    String tooLargeMessage = 'файл слишком велик.',
  }) async {
    writes++;
    if (error != null) throw error!;
    return saved?.future ?? Future.value(true);
  }
}
