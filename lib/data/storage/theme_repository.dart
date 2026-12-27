import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:flutter/foundation.dart';

class ThemeRepository extends ChangeNotifier {
  ThemeRepository(this.files);

  final AppDataFiles files;
  final Map<String, String> _paths = {};
  List<AppThemeDefinition> _themes = [];
  List<String> _warnings = [];
  Future<void> _pending = Future.value();
  StreamSubscription<void>? _watcher;
  Timer? _debounce;
  bool _disposed = false;

  List<AppThemeDefinition> get themes => List.unmodifiable(_themes);
  List<String> get warnings => List.unmodifiable(_warnings);
  String get directory => files.pathFor('themes');
  Set<String> get themeIds => {
    ...AppThemeDefinition.builtIns.map((theme) => theme.id),
    ..._themes.map((theme) => theme.id),
  };

  Future<void> initialize() async {
    await reload();
    if (_disposed) return;
    try {
      _watcher = files.watchThemes().listen((_) {
        _debounce?.cancel();
        _debounce = Timer(
          const Duration(milliseconds: 250),
          () => unawaited(reload()),
        );
      }, onError: (Object error) => _reportDirectoryError(error));
    } catch (error) {
      _reportDirectoryError(error);
    }
  }

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> reload() => _serial(() async {
    final themes = <AppThemeDefinition>[];
    final paths = <String, String>{};
    final warnings = <String>[];
    final List<String> names;
    try {
      names = await files.listThemes();
    } catch (error) {
      _reportDirectoryError(error);
      return;
    }
    for (final path in names) {
      try {
        final css = await files.read(path, maxBytes: 64 * 1024);
        if (css == null) continue;
        final theme = fromFile(path, css);
        if (paths.containsKey(theme.id)) {
          throw const FormatException('повторный идентификатор темы');
        }
        paths[theme.id] = path;
        themes.add(theme);
      } catch (error) {
        final message = error is FormatException
            ? error.message
            : 'не удалось прочитать файл';
        warnings.add('${path.split('/').last}: $message');
      }
    }
    _paths
      ..clear()
      ..addAll(paths);
    _themes = themes;
    _warnings = warnings;
    if (!_disposed) notifyListeners();
  });

  void _reportDirectoryError(Object error) {
    _warnings = ['Не удалось прочитать папку тем: $error'];
    if (!_disposed) notifyListeners();
  }

  Future<AppThemeDefinition> save({
    required String name,
    required ThemePalette palette,
    String? id,
    bool allowCreateId = false,
  }) => _serial(() async {
    final cleanName = validateThemeName(name);
    final validated = ThemePalette.parseCss(palette.toCss());
    if (id != null && !isCustomThemeId(id)) {
      throw const FormatException(
        'Неверный идентификатор пользовательской темы.',
      );
    }
    if (id != null && !_paths.containsKey(id) && !allowCreateId) {
      throw const FormatException(
        'Редактируемая тема больше не найдена в папке.',
      );
    }
    final theme = AppThemeDefinition(
      id: id ?? newThemeId(),
      name: cleanName,
      palette: validated,
      css: validated.toCss(),
      description: 'пользовательская тема',
      builtIn: false,
    );
    final path = _paths[theme.id] ?? 'themes/${theme.id}.css';
    await files.writeAtomic(path, fileContents(theme));
    _paths[theme.id] = path;
    _themes = [..._themes.where((item) => item.id != theme.id), theme];
    if (!_disposed) notifyListeners();
    return theme;
  });

  Future<bool> remove(String id) => _serial(() async {
    final path = _paths[id];
    if (path == null) return false;
    await files.delete(path);
    _paths.remove(id);
    _themes = _themes.where((theme) => theme.id != id).toList();
    if (!_disposed) notifyListeners();
    return true;
  });

  /// Full backups and migration carry CSS; regular config files only refer to it.
  /// Snapshots the input before waiting for queued file operations.
  /// Replaces the collection unless [replace] is false for legacy migration.
  Future<void> restore(
    List<AppThemeDefinition> themes, {
    Future<void> Function()? apply,
    bool replace = true,
  }) {
    final snapshot = List<AppThemeDefinition>.unmodifiable(themes);
    return _serial(() async {
      final previous = <String, String?>{};
      final previousThemes = List.of(_themes);
      final previousPaths = Map.of(_paths);
      final targetPathsById = <String, String>{};
      final targetPaths = <String>{};
      try {
        for (final theme in snapshot) {
          if (!isCustomThemeId(theme.id)) {
            throw const FormatException('Неверный идентификатор темы.');
          }
          validateThemeName(theme.name);
          ThemePalette.parseCss(theme.palette.toCss());
          final path = _paths[theme.id] ?? 'themes/${theme.id}.css';
          if (!previous.containsKey(path)) {
            previous[path] = await files.read(path, maxBytes: 64 * 1024);
          }
          targetPathsById[theme.id] = path;
          targetPaths.add(path);
          await files.writeAtomic(path, fileContents(theme));
        }
        if (replace) {
          final stalePaths = previousPaths.values.toSet().difference(
            targetPaths,
          );
          for (final path in stalePaths) {
            if (!previous.containsKey(path)) {
              previous[path] = await files.read(path, maxBytes: 64 * 1024);
            }
            await files.delete(path);
          }
          _paths.clear();
          _themes = [];
        }
        for (final theme in snapshot) {
          _paths.putIfAbsent(theme.id, () => targetPathsById[theme.id]!);
          _themes = [..._themes.where((item) => item.id != theme.id), theme];
        }
        await apply?.call();
      } catch (_) {
        _themes = previousThemes;
        _paths
          ..clear()
          ..addAll(previousPaths);
        try {
          Object? rollbackError;
          for (final entry in previous.entries) {
            try {
              if (entry.value == null) {
                await files.delete(entry.key);
              } else {
                await files.writeAtomic(entry.key, entry.value!);
              }
            } catch (error) {
              rollbackError ??= error;
            }
          }
          if (rollbackError != null) {
            throw StateError(
              'Не удалось восстановить файлы тем в $directory: $rollbackError',
            );
          }
        } finally {
          if (!_disposed) notifyListeners();
        }
        rethrow;
      }
      if (!_disposed) notifyListeners();
    });
  }

  static String? themeIdFromCss(String css) {
    final metadata = RegExp(r'/\*\s*anishka-theme:\s*(\{[^\r\n]*\})\s*\*/')
        .firstMatch(css);
    if (metadata == null) return null;
    final value = jsonDecode(metadata.group(1)!);
    if (value is! Map || !isCustomThemeId(value['id'])) {
      throw const FormatException('Метаданные темы повреждены.');
    }
    return value['id'] as String;
  }

  static AppThemeDefinition fromFile(String path, String css) {
    final palette = ThemePalette.parseCss(css);
    final metadata = RegExp(r'/\*\s*anishka-theme:\s*(\{[^\r\n]*\})\s*\*/')
        .firstMatch(css);
    final filename = path
        .split('/')
        .last
        .replaceFirst(RegExp(r'\.css$', caseSensitive: false), '');
    String id = 'custom-file-${stableThemeHash(path)}';
    String name = filename;
    if (metadata != null) {
      final value = jsonDecode(metadata.group(1)!);
      if (value is! Map ||
          !isCustomThemeId(value['id']) ||
          value['name'] is! String) {
        throw const FormatException('метаданные темы повреждены');
      }
      id = value['id'] as String;
      name = value['name'] as String;
    } else {
      final title = RegExp(r'^\s*/\*\s*([^\r\n]*?)\s*\*/')
          .firstMatch(css)
          ?.group(1);
      if (title != null && title.trim().isNotEmpty && title.length <= 48) {
        name = title.trim();
      }
    }
    return AppThemeDefinition(
      id: id,
      name: validateThemeName(name),
      palette: palette,
      css: palette.toCss(),
      builtIn: false,
      description: 'пользовательская тема',
    );
  }

  static String fileContents(AppThemeDefinition theme) =>
      '/* anishka-theme: ${jsonEncode({'id': theme.id, 'name': theme.name}).replaceAll('*/', r'*\u002f')} */\n${theme.palette.toCss(name: theme.name)}';

  /// Allow the owner to wait for the directory watcher and outstanding I/O.
  Future<void> close() {
    if (!_disposed) dispose();
    return _pending;
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _pending = Future.wait<void>([_pending, ?_watcher?.cancel()]);
    super.dispose();
  }
}

String validateThemeName(String name) {
  final clean = name.trim();
  if (clean.isEmpty ||
      clean.length > 48 ||
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(clean)) {
    throw const FormatException(
      'Укажите название темы длиной от 1 до 48 символов без переносов строк.',
    );
  }
  return clean;
}

bool isCustomThemeId(Object? id) =>
    id is String && RegExp(r'^custom-[a-zA-Z0-9_-]{1,90}$').hasMatch(id);

String newThemeId() {
  final random = Random.secure();
  return 'custom-${List.generate(4, (_) => random.nextInt(0x10000).toRadixString(16).padLeft(4, '0')).join()}';
}

String stableThemeHash(String value) {
  var hash = 0x811c9dc5;
  for (final unit in value.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}
