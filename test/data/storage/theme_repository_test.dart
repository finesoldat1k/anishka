import 'dart:async';

import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/theme_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Files files;
  late ThemeRepository repository;
  late AppThemeDefinition original;
  late AppThemeDefinition replacement;

  setUp(() {
    files = _Files();
    repository = ThemeRepository(files);
    original = AppThemeDefinition(
      id: 'custom-original',
      name: 'Original',
      palette: ThemePalette.forest,
      builtIn: false,
    );
    replacement = AppThemeDefinition(
      id: 'custom-replacement',
      name: 'Replacement',
      palette: ThemePalette.ocean,
      builtIn: false,
    );
  });
  tearDown(() => repository.dispose());

  test('restore snapshots its input before waiting in the queue', () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    final blocking = repository.restore(
      const [],
      apply: () {
        entered.complete();
        return release.future;
      },
    );
    await entered.future;

    final themes = [original];
    final restoring = repository.restore(themes);
    themes
      ..clear()
      ..add(replacement);
    release.complete();
    await blocking;
    await restoring;

    expect(repository.themes.map((theme) => theme.id), [original.id]);
    expect(files.contents, {
      'themes/${original.id}.css': ThemeRepository.fileContents(original),
    });
    await repository.reload();
    expect(repository.themes.map((theme) => theme.id), [original.id]);
  });

  test('replace restore removes themes absent from the backup', () async {
    await repository.restore([original, replacement]);
    final previous = Map<String, String>.of(files.contents);

    await repository.restore([original]);

    expect(repository.themes, [original]);
    expect(files.contents, {
      'themes/${original.id}.css': previous['themes/${original.id}.css'],
    });
    await repository.reload();
    expect(repository.themes.map((theme) => theme.id), [original.id]);
  });

  test('replace restore retains an existing theme file path', () async {
    final path = 'themes/custom-original-alias.css';
    files.contents[path] = ThemeRepository.fileContents(original);
    await repository.reload();
    final updated = AppThemeDefinition(
      id: original.id,
      name: 'Updated original',
      palette: ThemePalette.ocean,
      builtIn: false,
    );

    await repository.restore([updated]);
    expect(await repository.remove(original.id), isTrue);

    expect(files.contents, isEmpty);
    expect(repository.themes, isEmpty);
  });

  test('replace restore rolls back removed themes when apply fails', () async {
    await repository.restore([original, replacement]);
    final previous = Map<String, String>.of(files.contents);
    final failure = StateError('config import failed');

    await expectLater(
      repository.restore([original], apply: () async => throw failure),
      throwsA(same(failure)),
    );

    expect(repository.themes, [original, replacement]);
    expect(files.contents, previous);
  });

  test('appearance restore replaces the existing custom theme set', () async {
    await repository.restore([original, replacement]);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final settings = AppSettingsStore(preferences, themeRepository: repository);
    addTearDown(settings.dispose);
    final backup = settings.toAppearanceJson()
      ..['themeId'] = original.id
      ..['customThemes'] = [
        {
          'id': original.id,
          'name': original.name,
          'css': original.palette.toCss(),
        },
      ];

    await settings.restoreAppearance(backup);

    expect(
      settings.themes.where((theme) => !theme.builtIn).map((theme) => theme.id),
      [original.id],
    );
    expect(files.contents.keys, ['themes/${original.id}.css']);
  });

  test('merge restore preserves existing themes for migration', () async {
    await repository.restore([original, replacement]);

    await repository.restore([original], replace: false);

    expect(repository.themes.map((theme) => theme.id), [
      replacement.id,
      original.id,
    ]);
    expect(
      files.contents.keys,
      containsAll([
        'themes/${original.id}.css',
        'themes/${replacement.id}.css',
      ]),
    );
  });

  test(
    'restore keeps files and registered themes aligned during writes',
    () async {
      final entered = Completer<void>();
      final release = Completer<void>();
      files.beforeWrite = (_, _) {
        entered.complete();
        return release.future;
      };
      final themes = [original];
      final restoring = repository.restore(themes);
      await entered.future;

      themes[0] = replacement;
      release.complete();
      await restoring;

      expect(files.contents, {
        'themes/${original.id}.css': ThemeRepository.fileContents(original),
      });
      expect(repository.themes.map((theme) => theme.id), [original.id]);
      expect(await repository.remove(original.id), isTrue);
      expect(repository.themes, isEmpty);
      expect(files.contents, isEmpty);
    },
  );

  for (final existingTheme in [false, true]) {
    test(
      existingTheme
          ? 'failed restore preserves the original file with repeated theme IDs'
          : 'failed restore removes a new file with repeated theme IDs',
      () async {
        if (existingTheme) await repository.restore([original]);
        final previous = Map<String, String>.of(files.contents);
        final first = AppThemeDefinition(
          id: original.id,
          name: 'First imported theme',
          palette: ThemePalette.ocean,
          builtIn: false,
        );
        final last = AppThemeDefinition(
          id: original.id,
          name: 'Last imported theme',
          palette: ThemePalette.sakura,
          builtIn: false,
        );
        final failure = StateError('config import failed');

        await expectLater(
          repository.restore([first, last], apply: () async => throw failure),
          throwsA(same(failure)),
        );

        expect(repository.themes, [if (existingTheme) original]);
        expect(files.contents, previous);
        await repository.reload();
        expect(repository.themes.map((theme) => theme.name), [
          if (existingTheme) original.name,
        ]);
      },
    );
  }

  for (final existingFiles in [false, true]) {
    test(
      existingFiles
          ? 'rollback restores later files after one write fails'
          : 'rollback deletes later files after one deletion fails',
      () async {
        if (existingFiles) await repository.restore([original, replacement]);
        final previous = Map<String, String>.of(files.contents);
        final first = AppThemeDefinition(
          id: original.id,
          name: 'Imported original',
          palette: ThemePalette.sakura,
          builtIn: false,
        );
        final last = AppThemeDefinition(
          id: replacement.id,
          name: 'Imported replacement',
          palette: ThemePalette.violet,
          builtIn: false,
        );
        final failedPath = 'themes/${original.id}.css';
        final rollbackFailure = StateError('rollback unavailable');
        var notifications = 0;
        repository.addListener(() => notifications++);

        await expectLater(
          repository.restore(
            [first, last],
            apply: () async {
              if (existingFiles) {
                files.beforeWrite = (name, _) async {
                  if (name == failedPath) throw rollbackFailure;
                };
              } else {
                files.beforeDelete = (name) async {
                  if (name == failedPath) throw rollbackFailure;
                };
              }
              throw StateError('config import failed');
            },
          ),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              allOf(
                contains(files.directory),
                contains(rollbackFailure.toString()),
              ),
            ),
          ),
        );

        expect(files.contents, {
          ...previous,
          failedPath: ThemeRepository.fileContents(first),
        });
        expect(repository.themes, [
          if (existingFiles) ...[original, replacement],
        ]);
        expect(notifications, 1);
      },
    );
  }
}

class _Files implements AppDataFiles {
  final Map<String, String> contents = {};
  Future<void> Function(String name, String contents)? beforeWrite;
  Future<void> Function(String name)? beforeDelete;

  @override
  String get directory => '/themes-test';

  @override
  bool get isVirtual => true;

  @override
  String pathFor(String name) => '$directory/$name';

  @override
  Future<String?> read(String name, {int maxBytes = 8 * 1024 * 1024}) async =>
      contents[name];

  @override
  Future<void> writeAtomic(String name, String contents) async {
    await beforeWrite?.call(name, contents);
    this.contents[name] = contents;
  }

  @override
  Future<void> delete(String name) async {
    await beforeDelete?.call(name);
    contents.remove(name);
  }

  @override
  Future<List<String>> listLibraryAnime() async => const [];

  @override
  Future<List<String>> listThemes() async => contents.keys.toList();

  @override
  Stream<void> watchThemes() => const Stream.empty();
}
