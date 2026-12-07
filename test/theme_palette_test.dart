import 'dart:convert';
import 'dart:io';

import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/theme_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('built-in themes contain every token and survive CSS round-trip', () {
    expect(AppThemeDefinition.builtIns, hasLength(9));
    for (final theme in AppThemeDefinition.builtIns) {
      expect(theme.palette.colors.keys, containsAll(ThemePalette.tokens));
      final parsed = ThemePalette.parseCss(
        theme.palette.toCss(name: theme.name),
      );
      for (final token in ThemePalette.tokens) {
        expect(parsed[token], theme.palette[token], reason: '--$token');
      }
    }
  });

  test('documented example theme is importable', () {
    const path = 'docs/examples/forest-night.css';
    final css = File(path).readAsStringSync();
    final theme = ThemeRepository.fromFile(path, css);
    final palette = theme.palette;
    expect(theme.id, 'custom-forest-night');
    expect(theme.name, 'Лесная ночь');
    expect(theme.builtIn, isFalse);
    expect(palette.colors.keys, containsAll(ThemePalette.tokens));
    expect(palette['accent-glow'], 0x26ffffff);
    expect(palette['border'], 0x14ffffff);
  });

  test('CSS parser accepts transparency and reports invalid values', () {
    final css = ThemePalette.defaultPalette.toCss();
    expect(
      ThemePalette.parseCss(css).colors,
      ThemePalette.defaultPalette.colors,
    );

    expect(
      () =>
          ThemePalette.parseCss(css.replaceFirst('--border: ', '--border-x: ')),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => ThemePalette.parseCss(css.replaceFirst('#0B0A09', '#0B0A')),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => ThemePalette.parseCss(
        css.replaceFirst('--text:', '--text: #000000; --ignored:'),
      ),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => ThemePalette.parseCss(
        css
            .replaceFirst('--text-soft: ', '--text-soft: ')
            .replaceFirst(
              RegExp(r'--text-soft: #[0-9A-Fa-f]+;'),
              '--text-soft: #111111;',
            ),
      ),
      throwsA(isA<FormatException>()),
      reason: 'text-soft must keep enough contrast with the background',
    );
  });

  for (final entry in {'ASCII': 'x', 'Cyrillic': 'я', 'emoji': '🎨'}.entries) {
    test('CSS size limit counts UTF-8 bytes in ${entry.key} comments', () {
      const maxBytes = 64 * 1024;
      final css = ThemePalette.forest.toCss();
      final available = maxBytes - utf8.encode('/**/\n$css').length;
      final symbolBytes = utf8.encode(entry.value).length;
      final padding = List.filled(available ~/ symbolBytes, entry.value).join();
      final remainder = List.filled(available % symbolBytes, ' ').join();
      final source = '/*$padding$remainder*/\n$css';

      expect(utf8.encode(source), hasLength(maxBytes));
      expect(ThemePalette.parseCss(source).colors, ThemePalette.forest.colors);
      expect(() => ThemePalette.parseCss('$source '), throwsFormatException);
    });
  }

  test('imports, persists and resets a custom CSS theme', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettingsStore(prefs);
    addTearDown(settings.dispose);

    final css = ThemePalette.violet.toCss(name: 'аметист из файла');
    final imported = await settings.importCssTheme(
      name: 'аметист из файла',
      css: css,
    );

    expect(imported.builtIn, isFalse);
    expect(imported.id, startsWith('custom-'));
    expect(settings.themeId, imported.id);
    expect(settings.themePalette['planned'], ThemePalette.violet['planned']);
    expect(settings.themes.where((theme) => !theme.builtIn), hasLength(1));

    final restored = AppSettingsStore(prefs);
    addTearDown(restored.dispose);
    expect(restored.themeId, imported.id);
    expect(restored.selectedTheme.name, 'аметист из файла');

    restored.selectTheme(AppThemeDefinition.graphite.id);
    expect(restored.themeId, AppThemeDefinition.graphite.id);
    expect(restored.isAppearanceDefault, isTrue);
  });

  test('removing the selected custom theme returns to graphite', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettingsStore(prefs);
    addTearDown(settings.dispose);
    final imported = await settings.importCssTheme(
      name: 'удаляемая',
      css: ThemePalette.sakura.toCss(),
    );

    expect(await settings.removeCustomTheme(imported.id), isTrue);
    expect(settings.themeId, AppThemeDefinition.graphite.id);
    expect(settings.themes.any((theme) => theme.id == imported.id), isFalse);

    final restored = AppSettingsStore(prefs);
    addTearDown(restored.dispose);
    expect(restored.themeId, AppThemeDefinition.graphite.id);
    expect(restored.themes.any((theme) => theme.id == imported.id), isFalse);
  });

  test('appearance backup restores selected custom theme', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettingsStore(prefs);
    addTearDown(settings.dispose);
    final css = ThemePalette.ocean.toCss(name: 'океан из файла');
    await settings.importCssTheme(name: 'океан из файла', css: css);
    settings.setViewMode(AnimeViewMode.list);

    final backup = settings.toAppearanceJson();
    expect(backup['themeId'], settings.themeId);
    expect(backup['customThemes'], hasLength(1));

    final restored = AppSettingsStore(prefs);
    addTearDown(restored.dispose);
    await restored.restoreAppearance(
      backup.map((key, value) => MapEntry(key, value)),
    );

    expect(restored.themeId, settings.themeId);
    expect(restored.viewMode, AnimeViewMode.list);
    expect(restored.selectedTheme.name, 'океан из файла');
  });

  test('appearance restore keeps the validated theme while saving', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettingsStore(prefs);
    addTearDown(settings.dispose);
    final backup = settings.toAppearanceJson()..['themeId'] = 'forest';

    final restoring = settings.restoreAppearance(backup);
    backup['themeId'] = 'ocean';
    await restoring;

    expect(settings.themeId, 'forest');
    final restored = AppSettingsStore(prefs);
    addTearDown(restored.dispose);
    expect(restored.themeId, 'forest');
  });

  test(
    'appearance restore snapshots fields before notifying listeners',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettingsStore(prefs);
      addTearDown(settings.dispose);
      final customTheme = <String, dynamic>{
        'id': 'custom-backup',
        'name': 'Backup theme',
        'css': ThemePalette.forest.toCss(),
      };
      final backup = settings.toAppearanceJson()
        ..['view'] = 'list'
        ..['textSize'] = 'large'
        ..['iconSize'] = 'large'
        ..['cardSize'] = 'compact'
        ..['density'] = 'comfortable'
        ..['themeId'] = 'custom-backup'
        ..['customThemes'] = [customTheme];
      final expected = jsonDecode(jsonEncode(backup));
      var changed = false;
      settings.addListener(() {
        if (changed) return;
        changed = true;
        backup
          ..['textSize'] = 'small'
          ..['iconSize'] = 'small'
          ..['cardSize'] = 'large'
          ..['density'] = 'compact'
          ..['themeId'] = 'ocean';
        customTheme
          ..['id'] = 'custom-replacement'
          ..['name'] = 'Replacement theme'
          ..['css'] = ThemePalette.ocean.toCss();
      });

      await settings.restoreAppearance(backup);

      expect(changed, isTrue);
      expect(settings.toAppearanceJson(), expected);
      final restored = AppSettingsStore(prefs);
      addTearDown(restored.dispose);
      expect(restored.toAppearanceJson(), expected);
    },
  );
}
