import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_backup_service.dart';
import 'package:anishka/data/storage/app_data_files_native.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/app_storage.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/data/storage/theme_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingFiles extends NativeAppDataFiles {
  _FailingFiles(super.directory);
  bool failNextConfigWrite = false;
  final List<String> writes = [];

  @override
  Future<void> writeAtomic(String name, String contents) async {
    writes.add(name);
    if (name == 'config.json' && failNextConfigWrite) {
      failNextConfigWrite = false;
      throw const FileSystemException('simulated write failure');
    }
    await super.writeAtomic(name, contents);
  }
}

class _MissingSourceAsset extends CachingAssetBundle {
  _MissingSourceAsset(this.missing);
  final String missing;

  @override
  Future<ByteData> load(String key) async {
    if (key.endsWith(missing)) throw const FormatException('missing asset');
    return rootBundle.load(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late _FailingFiles files;
  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    directory = await Directory.systemTemp.createTemp('anishka-config-test-');
    files = _FailingFiles(directory.path);
  });
  tearDown(() => directory.delete(recursive: true));

  Future<AppStorage> open() async {
    final storage = await AppStorage.open(preferences, files: files);
    addTearDown(storage.library.dispose);
    addTearDown(storage.config.dispose);
    addTearDown(storage.themes.dispose);
    addTearDown(storage.sourceModules.dispose);
    return storage;
  }

  test(
    'damaged video assets do not prevent startup or hide healthy modules',
    () async {
      for (final missing in ['manifest.json', 'kodik.js']) {
        final storage = await AppStorage.open(
          preferences,
          files: files,
          sourceAssets: _MissingSourceAsset(missing),
        );
        final ids = storage.sourceModules.bundledModules.map(
          (module) => module.id,
        );
        expect(ids, hasLength(missing == 'manifest.json' ? 0 : 7));
        expect(ids, isNot(contains('kodik')));
        storage.config.dispose();
        storage.themes.dispose();
        storage.sourceModules.dispose();
      }
    },
  );

  test('documented config imports with the shipped default settings', () async {
    final storage = await open();
    expect(
      storage.sourceModules.bundledModules.map((module) => module.id).toSet(),
      {
        'anilibria',
        'anilibme',
        'animevost',
        'hdrezka',
        'kodik',
        'sameband',
        'sibnet',
        'yani',
      },
    );
    final source = File('docs/examples/config.json').readAsStringSync();
    final preview = AppConfigPreview.parse(source);
    final defaults = jsonDecode(await storage.config.exportJson()) as Map;
    expect(preview.settings, defaults['settings']);
    await storage.config.importJson(source, themeIds: storage.themes.themeIds);
    expect(jsonDecode(await storage.config.exportJson()), jsonDecode(source));
  });

  test('external atomic CSS replacement is loaded automatically', () async {
    final storage = await open();
    final loaded = Completer<void>();
    void onChange() {
      if (!loaded.isCompleted &&
          storage.themes.themes.any(
            (theme) => theme.name == 'из внешнего редактора',
          )) {
        loaded.complete();
      }
    }

    storage.themes.addListener(onChange);
    addTearDown(() => storage.themes.removeListener(onChange));
    await files.writeAtomic(
      'themes/editor.css',
      ThemePalette.forest.toCss(name: 'из внешнего редактора'),
    );
    await loaded.future.timeout(const Duration(seconds: 5));
    expect(
      storage.themes.themes.single.palette.colors,
      ThemePalette.forest.colors,
    );
  });

  test(
    'all preference groups persist to config.json and survive restart',
    () async {
      final storage = await open();
      final settings = AppSettingsStore(
        preferences,
        config: storage.config,
        themeRepository: storage.themes,
      );
      final playback = PlaybackSettingsStore(
        preferences,
        config: storage.config,
      );
      final services = AppServices(
        prefs: preferences,
        config: storage.config,
        sourceModules: storage.sourceModules,
      );
      addTearDown(settings.dispose);
      addTearDown(playback.dispose);
      addTearDown(services.dispose);
      settings.setTextSize(AppTextSize.large);
      settings.setHolidayDecorations(true);
      settings.setProxyEnabled(false);
      playback.setVolume(37);
      playback.setSubtitles(SubtitlePreference.english);
      await services.recordSourceSelection('kodik');
      await storage.config.flush();

      final json = jsonDecode((await files.read('config.json'))!) as Map;
      expect(json['version'], 2);
      expect(json['settings']['appearance']['textSize'], 'large');
      expect(json['settings']['appearance']['holidayDecorations'], isTrue);
      expect(
        json['settings']['appearance'].containsKey('customThemes'),
        isFalse,
      );
      expect(json['settings']['playback']['volume'], 37);
      expect(json['settings']['images']['proxyEnabled'], isFalse);
      expect(json['settings']['sources']['videoEnabled'], contains('kodik'));
      expect(
        json['settings']['sources']['videoUsage']['kodik'],
        services.canRunSourceModules ? 1 : isNull,
      );
      expect(preferences.containsKey('anishka.playback.volume.v1'), isFalse);

      final restored = await open();
      final restoredServices = AppServices(
        prefs: preferences,
        config: restored.config,
        sourceModules: restored.sourceModules,
      );
      addTearDown(restoredServices.dispose);
      expect(
        restoredServices.sourceUsage,
        restoredServices.canRunSourceModules ? {'kodik': 1} : isEmpty,
      );
      expect(
        restoredServices.preferredSourceOrder,
        restoredServices.canRunSourceModules ? contains('kodik') : isEmpty,
      );
      expect(restored.config.getValue('anishka.playback.volume.v1'), 37);
      expect(restored.config.getValue('anishka.appearance.holiday.v1'), isTrue);
      expect(
        restored.config.getValue('anishka.playback.subtitles.v1'),
        'english',
      );
    },
  );

  test(
    'old configs without library usage import with an empty history',
    () async {
      final storage = await open();
      final root = jsonDecode(await storage.config.exportJson()) as Map;
      root['settings']['sources'].remove('videoUsage');
      final source = jsonEncode(root);
      expect(
        AppConfigPreview.parse(source).settings['sources']['videoUsage'],
        isEmpty,
      );
      await storage.config.importJson(
        source,
        themeIds: storage.themes.themeIds,
      );
      final services = AppServices(
        prefs: preferences,
        config: storage.config,
        sourceModules: storage.sourceModules,
      );
      addTearDown(services.dispose);
      expect(services.sourceUsage, isEmpty);
      expect(
        services.preferredSourceOrder.take(3).toList(),
        services.canRunSourceModules ? ['anilibria', 'yani', 'kodik'] : isEmpty,
      );
    },
  );

  test(
    'configs without holiday decorations import with the default disabled',
    () async {
      final storage = await open();
      final root = jsonDecode(await storage.config.exportJson()) as Map;
      root['settings']['appearance'].remove('holidayDecorations');
      final source = jsonEncode(root);
      expect(
        AppConfigPreview.parse(source)
            .settings['appearance']['holidayDecorations'],
        isFalse,
      );
      await storage.config.importJson(
        source,
        themeIds: storage.themes.themeIds,
      );
      expect(storage.config.getValue('anishka.appearance.holiday.v1'), isFalse);
    },
  );

  test('invalid usage resets independently and cannot be imported', () async {
    final storage = await open();
    final root = jsonDecode(await storage.config.exportJson()) as Map;
    root['settings']['sources']['videoUsage'] = {'kodik': -1};
    root['settings']['playback']['volume'] = 51;
    expect(
      () => AppConfigPreview.parse(jsonEncode(root)),
      throwsFormatException,
    );
    await files.writeAtomic('config.json', jsonEncode(root));
    final restored = await open();
    expect(restored.config.getValue('anishka.sources.video.usage.v1'), isEmpty);
    expect(restored.config.getValue('anishka.playback.volume.v1'), 51);
  });

  test(
    'missing, wrong-type and out-of-range fields reset independently',
    () async {
      final storage = await open();
      final root =
          jsonDecode(await storage.config.exportJson()) as Map<String, dynamic>;
      root['settings']['playback']['volume'] = 200;
      root['settings']['playback']['autoNextEpisode'] = 'true';
      root['settings']['playback']['quality'] = 'q720';
      root['settings']['appearance'].remove('textSize');
      root['settings']['appearance']['view'] = 'list';
      root['settings']['images']['preferredProxy'] = 'unknown-proxy';
      root['settings']['sources']['videoOrder'] = ['kodik', 'kodik'];
      await files.writeAtomic('config.json', jsonEncode(root));

      final restored = await open();
      expect(restored.config.getValue('anishka.playback.volume.v1'), 100);
      expect(
        restored.config.getValue('anishka.playback.auto.next.episode.v1'),
        false,
      );
      expect(restored.config.getValue('anishka.playback.quality.v1'), 'q720');
      expect(
        restored.config.getValue('anishka.appearance.text.v1'),
        'standard',
      );
      expect(restored.config.getValue('anishka.appearance.view.v1'), 'list');
      expect(
        restored.config.getValue('anishka.images.proxy.preferred.v1'),
        isNull,
      );
      expect(
        restored.config.getValue('anishka.sources.video.order.v1'),
        isEmpty,
      );
      final repaired = jsonDecode(await restored.config.exportJson());
      expect(repaired['settings']['playback']['volume'], 100);
      expect(restored.config.recoveryMessage, isNotNull);
    },
  );

  test(
    'unreadable config and unsupported version reset the whole config',
    () async {
      for (final bad in [
        '{broken',
        '[]',
        '{"format":"anishka-config","version":99}',
      ]) {
        await files.writeAtomic('config.json', bad);
        final restored = await open();
        expect(restored.config.getValue('anishka.appearance.view.v1'), 'grid');
        expect(restored.config.getValue('anishka.playback.volume.v1'), 100);
        expect(restored.config.recoveryMessage, isNotNull);
        expect(
          AppConfigPreview.parse(await restored.config.exportJson()).version,
          2,
        );
      }
    },
  );

  test(
    'legacy preferences and CSS migrate once; deleted config uses defaults',
    () async {
      await preferences.setString('anishka.appearance.view.v1', 'list');
      await preferences.setDouble('anishka.playback.volume.v1', 43);
      final old = AppSettingsStore(preferences);
      final custom = await old.importCssTheme(
        name: 'старая тема',
        css: ThemePalette.forest.toCss(),
      );
      old.dispose();

      final storage = await open();
      expect(storage.config.getValue('anishka.appearance.view.v1'), 'list');
      expect(storage.config.getValue('anishka.appearance.theme.v1'), custom.id);
      expect(storage.themes.themes.single.name, 'старая тема');
      expect(
        await files.read('themes/${custom.id}.css'),
        contains('--background:'),
      );

      await files.delete('config.json');
      final restored = await open();
      expect(restored.config.getValue('anishka.appearance.view.v1'), 'grid');
      expect(restored.config.getValue('anishka.playback.volume.v1'), 100);
      expect(restored.themes.themes.single.id, custom.id);
    },
  );

  test('export copies the file and import backs up before applying all live stores', () async {
    final storage = await open();
    final settings = AppSettingsStore(
      preferences,
      config: storage.config,
      themeRepository: storage.themes,
    );
    final playback = PlaybackSettingsStore(preferences, config: storage.config);
    final services = AppServices(
      prefs: preferences,
      config: storage.config,
      sourceModules: storage.sourceModules,
    );
    addTearDown(settings.dispose);
    addTearDown(playback.dispose);
    addTearDown(services.dispose);
    final backup = AppBackupService(
      library: storage.library,
      appearance: settings,
      playback: playback,
      services: services,
    );
    final original = await files.read('config.json');
    expect(await backup.exportConfigJson(), original);
    expect(await backup.exportConfigJson(), original);
    final root = jsonDecode(original!) as Map;
    root['settings']['playback']['volume'] = 22;
    root['settings']['appearance']['view'] = 'list';
    root['settings']['sources']['videoEnabled'] = ['anilibria'];
    root['settings']['sources']['videoUsage'] = {'yani': 3};
    final source = '${jsonEncode(root)}\n';
    files.writes.clear();
    await backup.importConfig(AppConfigPreview.parse(source));
    expect(files.writes.take(2), ['config.json.bak', 'config.json']);
    expect(await files.read('config.json.bak'), original);
    expect(await backup.exportConfigJson(), source);
    expect(settings.viewMode, AnimeViewMode.list);
    expect(playback.volume, 22);
    expect(
      services.enabledSources,
      hasLength(services.canRunSourceModules ? 8 : 0),
    );
    expect(services.sourceUsage, {'yani': 3});
    expect(storage.library.countFavorites(), 0);
  });

  test(
    'invalid imports and failed writes restore exact file and live settings',
    () async {
      final storage = await open();
      await storage.config.setValue('anishka.playback.volume.v1', 46.0);
      final original = await storage.config.exportJson();
      final root = jsonDecode(original) as Map;
      root['settings']['playback']['volume'] = 'broken';
      for (final source in ['{', jsonEncode(root)]) {
        await expectLater(
          storage.config.importJson(source, themeIds: storage.themes.themeIds),
          throwsA(isA<FormatException>()),
        );
        expect(await files.read('config.json'), original);
        expect(await files.read('config.json.bak'), original);
        expect(storage.config.getValue('anishka.playback.volume.v1'), 46);
      }
      files.failNextConfigWrite = true;
      await expectLater(
        storage.config.importJson(original, themeIds: storage.themes.themeIds),
        throwsA(isA<FileSystemException>()),
      );
      expect(await files.read('config.json'), original);
      expect(await files.read('config.json.bak'), original);
    },
  );

  test('missing custom theme in an imported config rolls back', () async {
    final storage = await open();
    final original = await storage.config.exportJson();
    final root = jsonDecode(original) as Map;
    root['settings']['appearance']['themeId'] = 'custom-missing';
    await expectLater(
      storage.config.importJson(
        jsonEncode(root),
        themeIds: storage.themes.themeIds,
      ),
      throwsA(isA<FormatException>()),
    );
    expect(await storage.config.exportJson(), original);
  });

  test(
    'theme files load, edit in place, clone independently and survive restart',
    () async {
      final storage = await open();
      final repo = storage.themes;
      final first = await repo.save(
        name: 'первая',
        palette: ThemePalette.violet,
      );
      final clone = await repo.save(name: 'клон', palette: first.palette);
      expect(first.id, isNot(clone.id));
      final changed = await repo.save(
        id: first.id,
        name: 'переименована',
        palette: ThemePalette.ocean,
      );
      expect(changed.id, first.id);
      await files.writeAtomic(
        'themes/external.css',
        ThemePalette.forest.toCss(name: 'из папки'),
      );
      await files.writeAtomic(
        'themes/broken.css',
        ':root { --background: invalid; }',
      );
      await repo.reload();
      expect(repo.themes, hasLength(3));
      expect(repo.warnings.single, contains('broken.css'));
      expect(
        repo.themes.firstWhere((theme) => theme.id == clone.id).palette.colors,
        first.palette.colors,
      );

      final restored = await open();
      expect(
        restored.themes.themes.firstWhere((theme) => theme.id == first.id).name,
        'переименована',
      );
      expect(
        restored.themes.themes
            .firstWhere((theme) => theme.id == first.id)
            .palette
            .colors,
        ThemePalette.ocean.colors,
      );
      expect(
        restored.themes.themes.any((theme) => theme.name == 'из папки'),
        isTrue,
      );
    },
  );

  test(
    'removing an active theme file falls back and persists graphite',
    () async {
      final storage = await open();
      final settings = AppSettingsStore(
        preferences,
        config: storage.config,
        themeRepository: storage.themes,
      );
      addTearDown(settings.dispose);
      final theme = await settings.importCssTheme(
        name: 'временная',
        css: ThemePalette.sakura.toCss(),
      );
      await files.delete('themes/${theme.id}.css');
      await storage.themes.reload();
      await storage.config.flush();
      expect(settings.themeId, 'graphite');
      expect(
        storage.config.getValue('anishka.appearance.theme.v1'),
        'graphite',
      );
    },
  );

  test(
    'CSS export and reimport preserve the ID referenced by a config',
    () async {
      final storage = await open();
      final settings = AppSettingsStore(
        preferences,
        config: storage.config,
        themeRepository: storage.themes,
      );
      addTearDown(settings.dispose);
      final theme = await settings.importCssTheme(
        name: 'переносимая',
        css: ThemePalette.forest.toCss(),
      );
      final config = await storage.config.exportJson();
      final css = ThemeRepository.fileContents(theme);
      await settings.removeCustomTheme(theme.id);
      final imported = await settings.importCssTheme(
        name: theme.name,
        css: css,
      );
      expect(imported.id, theme.id);
      await storage.config.importJson(
        config,
        themeIds: storage.themes.themeIds,
      );
      expect(settings.themeId, theme.id);
    },
  );

  test(
    'full backup rolls back theme files together with a failed config',
    () async {
      final storage = await open();
      final settings = AppSettingsStore(
        preferences,
        config: storage.config,
        themeRepository: storage.themes,
      );
      final playback = PlaybackSettingsStore(
        preferences,
        config: storage.config,
      );
      final services = AppServices(
        prefs: preferences,
        config: storage.config,
        sourceModules: storage.sourceModules,
      );
      addTearDown(settings.dispose);
      addTearDown(playback.dispose);
      addTearDown(services.dispose);
      final theme = await settings.importCssTheme(
        name: 'исходная',
        css: ThemePalette.forest.toCss(),
      );
      final originalConfig = await storage.config.exportJson();
      final path = 'themes/${theme.id}.css';
      final originalTheme = await files.read(path);
      final backup = AppBackupService(
        library: storage.library,
        appearance: settings,
        playback: playback,
        services: services,
      );
      final root = jsonDecode(backup.exportJson()) as Map;
      root['settings']['appearance']['customThemes'][0]['css'] = ThemePalette
          .ocean
          .toCss();
      root['settings']['appearance']['customThemes'][0]['name'] = 'из копии';
      final preview = BackupPreview.parse(jsonEncode(root));
      files.failNextConfigWrite = true;
      await expectLater(
        backup.importJson(preview, replaceLibrary: true),
        throwsA(isA<FileSystemException>()),
      );
      expect(await files.read(path), originalTheme);
      expect(await files.read('config.json'), originalConfig);
      expect(settings.themePalette.colors, ThemePalette.forest.colors);
      expect(settings.selectedTheme.name, 'исходная');

      await backup.importJson(preview, replaceLibrary: true);
      expect(settings.themeId, theme.id);
      expect(settings.selectedTheme.name, 'из копии');
      expect(settings.themePalette.colors, ThemePalette.ocean.colors);
      expect(await files.read('config.json.bak'), originalConfig);
    },
  );
}
