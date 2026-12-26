import 'dart:convert';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/utils/json_utils.dart';

/// The same manifest and relative script names are used in assets and on disk.
class SourcePackage {
  const SourcePackage._({
    required this.id,
    required this.name,
    required this.version,
    required this.modules,
    required this.imported,
    required this.scriptNames,
    this.warnings = const [],
  });

  /// A single JSON import in storage without native package directories.
  SourcePackage.fromImport(SourceModule module)
    : id = module.id,
      name = module.displayName,
      version = module.version,
      modules = List.unmodifiable([module]),
      imported = true,
      scriptNames = const {},
      warnings = const [];

  static const bundledId = 'anishka';
  static const _format = 'anishka.source-package';
  static final _id = RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$');
  static final _script = RegExp(r'^[a-zA-Z0-9_-][a-zA-Z0-9._-]{0,123}\.js$');

  final String id;
  final String name;
  final String version;
  final List<SourceModule> modules;
  // File names belong to the manifest, not the executable or its fingerprint.
  final Map<String, String> scriptNames;
  final List<String> warnings;

  /// Only single-file JSON imports are managed by the remove/update buttons.
  /// Manually copied directories are never rewritten by those actions.
  final bool imported;

  SourcePackage withModules(
    List<SourceModule> active,
    Iterable<String> issues,
  ) => SourcePackage._(
    id: id,
    name: name,
    version: version,
    modules: List.unmodifiable(active),
    imported: imported && active.isNotEmpty,
    scriptNames: scriptNames,
    warnings: List.unmodifiable(issues),
  );

  static Map<String, String> forImport(SourceModule module) => {
    '${module.id}.js': module.script,
    'manifest.json': const JsonEncoder.withIndent('  ').convert({
      'format': _format,
      'version': 1,
      'id': module.id,
      'name': module.displayName,
      'packageVersion': module.version,
      'imported': true,
      'modules': [
        {...module.toJson(), 'script': '${module.id}.js'},
      ],
    }),
  };

  static Future<SourcePackage> read({
    required String folder,
    required Future<String?> Function(String filename) readFile,
    required List<String> warnings,
  }) async {
    if (!_id.hasMatch(folder)) {
      throw const FormatException('неверное название папки.');
    }
    final text = await readFile('manifest.json');
    if (text == null) throw const FormatException('нет manifest.json.');
    final json = asMap(jsonDecode(text));
    if (json['format'] != _format || json['version'] != 1) {
      throw const FormatException('неподдерживаемый формат manifest.json.');
    }
    if (json['id'] != folder) {
      throw const FormatException('id должен совпадать с названием папки.');
    }
    final name = json['name'];
    final version = json['packageVersion'];
    final items = json['modules'];
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > 120 ||
        version is! String ||
        version.trim().isEmpty ||
        version.length > 64 ||
        items is! List ||
        items.isEmpty ||
        items.length > 64) {
      throw const FormatException(
        'проверьте name, packageVersion и modules (1–64).',
      );
    }
    final modules = <SourceModule>[];
    final scriptNames = <String, String>{};
    for (final (index, value) in items.indexed) {
      final item = asMap(value);
      final filename = item['script'];
      try {
        if (filename is! String || !_script.hasMatch(filename)) {
          throw const FormatException(
            'script должен быть именем файла .js в папке пакета.',
          );
        }
        final script = await readFile(filename);
        if (script == null) {
          throw FormatException('не удалось прочитать $filename.');
        }
        final module = SourceModule.fromJson({...item, 'script': script});
        if (scriptNames.containsKey(module.id)) {
          throw FormatException('повторный id ${module.id}.');
        }
        scriptNames[module.id] = filename;
        modules.add(module);
      } catch (error) {
        final message = error is FormatException
            ? error.message
            : 'ошибка чтения файла.';
        warnings.add('$folder · модуль ${index + 1}: $message');
      }
    }
    return SourcePackage._(
      id: folder,
      name: name.trim(),
      version: version.trim(),
      modules: List.unmodifiable(modules),
      scriptNames: Map.unmodifiable(scriptNames),
      imported:
          folder != bundledId &&
          json['imported'] == true &&
          items.length == 1 &&
          modules.length == 1 &&
          modules.single.id == folder &&
          items.single['script'] == '$folder.js',
    );
  }
}
