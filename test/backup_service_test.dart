import 'dart:convert';

import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_backup_service.dart';
import 'package:anishka/data/storage/app_data_files_web.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/app_storage.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

AnimeRelease release(int id, {String name = 'тестовое аниме'}) {
  return AnimeRelease.fromSnapshot({
    'id': id,
    'alias': 'release-$id',
    'name': name,
    'poster': '/storage/$id.jpg',
    'is_ongoing': false,
    'episodes_total': 12,
  });
}

class BackupStores {
  BackupStores({
    required this.storage,
    required this.library,
    required this.settings,
    required this.playback,
    required this.services,
  });

  final AppStorage storage;
  final LibraryStore library;
  final AppSettingsStore settings;
  final PlaybackSettingsStore playback;
  final AppServices services;

  AppBackupService get backup => AppBackupService(
    library: library,
    appearance: settings,
    playback: playback,
    services: services,
  );

  void dispose() {
    library.dispose();
    settings.dispose();
    playback.dispose();
    services.dispose();
    storage.config.dispose();
    storage.themes.dispose();
  }
}

Future<BackupStores> stores() async {
  final prefs = await SharedPreferences.getInstance();
  final storage = await AppStorage.open(
    prefs,
    files: BrowserAppDataFiles(prefs),
  );
  return BackupStores(
    storage: storage,
    library: storage.library,
    settings: AppSettingsStore(prefs),
    playback: PlaybackSettingsStore(prefs),
    services: AppServices(
      prefs: prefs,
      config: storage.config,
      sourceModules: storage.sourceModules,
    ),
  );
}

class _FailingLibraryStore extends LibraryStore {
  _FailingLibraryStore(super.prefs, this.failure);

  final Object failure;

  @override
  Future<void> importBackup(
    LibraryImportSnapshot snapshot, {
    required bool replace,
  }) async {
    throw failure;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('export contains version, settings, categories and position', () async {
    final source = await stores();
    addTearDown(source.dispose);
    final watching = release(1, name: 'смотрю');
    final planned = release(2, name: 'в планах');
    source.library
      ..setStatus(watching, CollectionStatus.watching)
      ..toggleFavorite(watching)
      ..setStatus(planned, CollectionStatus.planned)
      ..saveProgress(releaseId: watching.id, episode: 2, voice: 'other', watched: true)
      ..saveProgress(
        releaseId: watching.id,
        episode: 4,
        voice: 'anilibria',
        positionSeconds: 321.5,
      );
    source.settings.setViewMode(AnimeViewMode.list);
    source.playback
      ..setVoiceLanguage(MediaLanguage.japanese)
      ..setVolume(42)
      ..setSkipSeconds(30);
    await source.services.recordSourceSelection('yani');
    final css = ThemePalette.violet.toCss(name: 'тестовая тема');
    await source.settings.importCssTheme(name: 'тестовая тема', css: css);

    final exported = source.backup.exportJson();
    final root = jsonDecode(exported) as Map<String, dynamic>;
    expect(root['format'], 'anishka-backup');
    expect(root['version'], 1);
    expect(root['exportedAt'], isA<String>());
    final library = root['library'] as Map<String, dynamic>;
    expect(library['watching'], hasLength(1));
    expect(library['planned'], hasLength(1));
    expect(library['favorites'], hasLength(1));
    expect((library['progress'] as Map)['1']['position_seconds'], 321.5);

    final preview = BackupPreview.parse(exported);
    expect(preview.watchingCount, 1);
    expect(preview.plannedCount, 1);
    expect(preview.favoriteCount, 1);
    expect(preview.progressCount, 1);
    expect(preview.library.progress[1]!.episode, 4);
    expect(preview.library.progress[1]!.watchedEpisodes, {2});
    expect(preview.settings['playback']['voiceLanguage'], 'japanese');
    root['settings']['playback'].remove('voiceLanguage');
    root['library']['progress']['1'].remove('watched_episodes');
    final legacy = BackupPreview.parse(jsonEncode(root));
    expect(legacy.settings['playback']['voiceLanguage'], 'russian');
    expect(legacy.library.progress[1]!.watchedEpisodes, isEmpty);
    expect(preview.library.progress[1]!.positionSeconds, 321.5);
    expect(
      preview.settings['sources']['videoUsage'],
      source.services.canRunSourceModules ? {'yani': 1} : isEmpty,
    );
  });

  test('replace restores data and merge keeps local additions', () async {
    final source = await stores();
    addTearDown(source.dispose);
    final first = release(1, name: 'первое');
    final second = release(2, name: 'второе');
    source.library
      ..setStatus(first, CollectionStatus.watching)
      ..toggleFavorite(first)
      ..setStatus(second, CollectionStatus.completed)
      ..saveProgress(
        releaseId: first.id,
        episode: 3,
        voice: 'voice-a',
        positionSeconds: 99.25,
      );
    source.settings.setViewMode(AnimeViewMode.list);
    await source.settings.importCssTheme(
      name: 'тестовая тема',
      css: ThemePalette.violet.toCss(),
    );
    source.playback.setVolume(37);
    await source.services.recordSourceSelection('kodik');
    final preview = BackupPreview.parse(source.backup.exportJson());

    SharedPreferences.setMockInitialValues({});
    final target = await stores();
    addTearDown(target.dispose);
    final extra = release(9, name: 'местное');
    target.library.setStatus(extra, CollectionStatus.planned);

    await target.backup.importJson(preview, replaceLibrary: true);
    expect(target.library.countStatus(CollectionStatus.watching), 1);
    expect(target.library.countStatus(CollectionStatus.completed), 1);
    expect(target.library.countFavorites(), 1);
    expect(target.library.entryFor(extra.id), isNull);
    final progress = target.library.progressFor(first.id)!;
    expect(progress.episode, 3);
    expect(progress.voice, 'voice-a');
    expect(progress.positionSeconds, 99.25);
    expect(target.settings.viewMode, AnimeViewMode.list);
    expect(target.settings.selectedTheme.name, 'тестовая тема');
    expect(target.playback.volume, 37);
    expect(
      target.services.sourceUsage,
      target.services.canRunSourceModules ? {'kodik': 1} : isEmpty,
    );

    target.library.setStatus(extra, CollectionStatus.planned);
    await target.backup.importJson(preview, replaceLibrary: false);
    expect(target.library.entryFor(extra.id), isNotNull);
    expect(target.library.countStatus(CollectionStatus.watching), 1);
    expect(target.library.countStatus(CollectionStatus.completed), 1);
  });

  test(
    'library write failure restores the previous application settings',
    () async {
      final source = await stores();
      source.settings.setViewMode(AnimeViewMode.list);
      source.playback.setVolume(37);
      await source.services.recordSourceSelection('kodik');
      final preview = BackupPreview.parse(source.backup.exportJson());
      source.dispose();

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = await AppStorage.open(
        prefs,
        files: BrowserAppDataFiles(prefs),
      );
      final failure = StateError('library write failed');
      final library = _FailingLibraryStore(prefs, failure);
      final settings = AppSettingsStore(prefs);
      final playback = PlaybackSettingsStore(prefs);
      final services = AppServices(
        prefs: prefs,
        config: storage.config,
        sourceModules: storage.sourceModules,
      );
      addTearDown(storage.config.dispose);
      addTearDown(storage.themes.dispose);
      addTearDown(library.dispose);
      addTearDown(settings.dispose);
      addTearDown(playback.dispose);
      addTearDown(services.dispose);
      final backup = AppBackupService(
        library: library,
        appearance: settings,
        playback: playback,
        services: services,
      );

      await expectLater(
        backup.importJson(preview, replaceLibrary: true),
        throwsA(same(failure)),
      );

      expect(settings.viewMode, AnimeViewMode.grid);
      expect(playback.volume, 100);
      expect(services.sourceUsage, isEmpty);
    },
  );

  test(
    'legacy backups without usage restore the default library order',
    () async {
      final source = await stores();
      addTearDown(source.dispose);
      final root = jsonDecode(source.backup.exportJson()) as Map;
      root['settings']['sources'].remove('videoUsage');
      root['settings']['sources']['videoEnabled'] = <String>[];
      root['settings']['sources']['videoOrder'] = ['sibnet'];
      await source.services.recordSourceSelection('kodik');
      await source.backup.importJson(
        BackupPreview.parse(jsonEncode(root)),
        replaceLibrary: false,
      );
      expect(source.services.sourceUsage, isEmpty);
      expect(
        source.services.enabledSources,
        hasLength(source.services.canRunSourceModules ? 8 : 0),
      );
      expect(
        source.services.preferredSourceOrder.take(3).toList(),
        source.services.canRunSourceModules
            ? ['anilibria', 'yani', 'kodik']
            : isEmpty,
      );
    },
  );

  test(
    'configuration profiles restore settings without changing the library',
    () async {
      final source = await stores();
      addTearDown(source.dispose);
      final anime = release(4, name: 'в конфиг не попадает');
      source.library.setStatus(anime, CollectionStatus.watching);
      source.settings.setViewMode(AnimeViewMode.list);
      await source.settings.importCssTheme(
        name: 'розовая',
        css: ThemePalette.sakura.toCss(),
      );
      source.playback.setVolume(31);

      final json = await source.backup.exportConfigJson();
      final root = jsonDecode(json) as Map<String, dynamic>;
      expect(root['format'], 'anishka-config');
      expect(root['version'], 1);
      expect(root.containsKey('library'), isFalse);
      final preview = AppConfigPreview.parse(json);
      expect(preview.customThemeCount, 1);
      expect(
        () => (preview.settings['sources'] as Map)['videoEnabled'].add('extra'),
        throwsUnsupportedError,
      );

      SharedPreferences.setMockInitialValues({});
      final target = await stores();
      addTearDown(target.dispose);
      final local = release(9, name: 'локальная запись');
      target.library.setStatus(local, CollectionStatus.planned);

      await target.backup.importConfig(preview);
      expect(target.settings.viewMode, AnimeViewMode.list);
      expect(target.settings.selectedTheme.name, 'розовая');
      expect(target.playback.volume, 31);
      expect(target.library.entryFor(local.id), isNotNull);
      expect(target.library.entryFor(anime.id), isNull);
    },
  );

  test('invalid configuration profiles are rejected before changes', () async {
    final target = await stores();
    addTearDown(target.dispose);
    target.settings.setViewMode(AnimeViewMode.list);
    final before = target.settings.viewMode;
    final valid = jsonDecode(
      await target.backup.exportConfigJson(),
    ) as Map<String, dynamic>;
    valid['version'] = 99;

    expect(
      () => AppConfigPreview.parse(jsonEncode(valid)),
      throwsA(isA<FormatException>()),
    );
    expect(target.settings.viewMode, before);
  });

  test('corrupt or unsupported files are rejected without changes', () async {
    final target = await stores();
    addTearDown(target.dispose);
    final anime = release(1);
    target.library.setStatus(anime, CollectionStatus.watching);

    expect(() => BackupPreview.parse('{'), throwsA(isA<FormatException>()));
    expect(() => BackupPreview.parse('[]'), throwsA(isA<FormatException>()));
    expect(
      () => BackupPreview.parse(
        jsonEncode({
          'format': 'anishka-backup',
          'version': 2,
          'exportedAt': DateTime.now().toIso8601String(),
          'settings': const {},
          'library': const {},
        }),
      ),
      throwsA(isA<FormatException>()),
    );

    final valid = target.backup.exportJson();
    final broken = jsonDecode(valid) as Map<String, dynamic>;
    (broken['library'] as Map<String, dynamic>)['progress'] = {
      '1': {'episode': 0, 'voice': 'x', 'updated_at': 'not-a-date'},
    };
    expect(
      () => BackupPreview.parse(jsonEncode(broken)),
      throwsA(isA<FormatException>()),
    );
    expect(target.library.countStatus(CollectionStatus.watching), 1);
  });
}
