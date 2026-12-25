import 'dart:convert';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:anishka/utils/json_utils.dart';

/// Persistent store for installed source packages and their trust decisions.
class SourceModuleStore {
  SourceModuleStore(this.files);

  static const _modulesFile = 'source-modules/index.json';
  static const _trustFile = 'source-modules/trust.json';
  static const _format = 'anishka.source-modules';
  static const _trustFormat = 'anishka.source-module-trust';
  static const _version = 1;

  final AppDataFiles files;
  List<SourceModule> _modules = const [];
  List<SourceModule> _bundledModules = const [];
  Map<String, SourceModuleTrustDecision> _trust = const {};
  bool _initialized = false;

  List<SourceModule> get modules {
    final modulesById = <String, SourceModule>{
      for (final module in _bundledModules) module.id: module,
    };
    for (final module in _modules) {
      modulesById.putIfAbsent(module.id, () => module);
    }
    // Keep the manifest order for bundled providers; installed packages are
    // already sorted by ID when they are read or installed.
    return List.unmodifiable(modulesById.values);
  }

  List<SourceModule> get installedModules => List.unmodifiable(_modules);
  List<SourceModule> get bundledModules => List.unmodifiable(_bundledModules);

  bool isBundled(SourceModule module) => _bundledModules.any(
    (bundled) =>
        bundled.id == module.id && bundled.fingerprint == module.fingerprint,
  );

  Future<void> setBundledModules(List<SourceModule> modules) async {
    await initialize();
    final ids = <String>{};
    for (final module in modules) {
      if (!ids.add(module.id)) {
        throw FormatException(
          'повторный id встроенного js-источника: ${module.id}',
        );
      }
    }
    _bundledModules = List.unmodifiable(modules);
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _modules = await _readModules();
    _trust = await _readTrust();
  }

  Future<SourceModule> installJson(String source) async {
    if (utf8.encode(source).length > 1024 * 1024) {
      throw const FormatException('пакет js-источника превышает 1 мб.');
    }
    final decoded = jsonDecode(source);
    final module = SourceModule.fromJson(decoded);
    await install(module);
    return module;
  }

  Future<void> install(SourceModule module) async {
    await initialize();
    if (_bundledModules.any((bundled) => bundled.id == module.id)) {
      throw const FormatException(
        'id занят встроенным источником; выберите другой id.',
      );
    }
    final next = [
      for (final current in _modules)
        if (current.id != module.id) current,
      module,
    ]..sort((a, b) => a.id.compareTo(b.id));
    await _writeModules(next);
    _modules = List.unmodifiable(next);
  }

  Future<void> remove(String id) async {
    await initialize();
    final next = _modules.where((module) => module.id != id).toList();
    if (next.length == _modules.length) return;
    if (_trust.containsKey(id)) {
      final trust = Map<String, SourceModuleTrustDecision>.of(_trust)
        ..remove(id);
      await _writeTrust(trust);
      _trust = Map.unmodifiable(trust);
    }
    await _writeModules(next);
    _modules = List.unmodifiable(next);
  }

  /// Returns null when the stored decision belongs to an older script.
  Future<bool?> trustFor(SourceModule module) async {
    await initialize();
    if (isBundled(module)) return true;
    final decision = _trust[module.id];
    if (decision == null || decision.fingerprint != module.fingerprint) {
      return null;
    }
    return decision.allowed;
  }

  Future<void> saveTrust(SourceModule module, bool allowed) async {
    await initialize();
    final trust = Map<String, SourceModuleTrustDecision>.of(_trust)
      ..[module.id] = SourceModuleTrustDecision(
        fingerprint: module.fingerprint,
        allowed: allowed,
      );
    await _writeTrust(trust);
    _trust = Map.unmodifiable(trust);
  }

  Future<List<SourceModule>> _readModules() async {
    try {
      final text = await files.read(_modulesFile, maxBytes: 8 * 1024 * 1024);
      if (text == null) return const [];
      final root = asMap(jsonDecode(text));
      if (root['format'] != _format || root['version'] != _version) {
        return const [];
      }
      final values = root['modules'];
      if (values is! List) return const [];
      final modules = <SourceModule>[];
      final ids = <String>{};
      for (final value in values) {
        try {
          final module = SourceModule.fromJson(value);
          if (ids.add(module.id)) modules.add(module);
        } on FormatException {
          // One bad community package must not disable the built-in sources.
        }
      }
      modules.sort((a, b) => a.id.compareTo(b.id));
      return List.unmodifiable(modules);
    } catch (_) {
      return const [];
    }
  }

  Future<Map<String, SourceModuleTrustDecision>> _readTrust() async {
    try {
      final text = await files.read(_trustFile, maxBytes: 512 * 1024);
      if (text == null) return const {};
      final root = asMap(jsonDecode(text));
      if (root['format'] != _trustFormat || root['version'] != _version) {
        return const {};
      }
      final raw = root['decisions'];
      if (raw is! Map) return const {};
      final result = <String, SourceModuleTrustDecision>{};
      for (final entry in raw.entries) {
        if (entry.key is! String) continue;
        try {
          result[entry.key as String] = SourceModuleTrustDecision.fromJson(
            entry.value,
          );
        } on FormatException {
          // Ignore only the damaged decision.
        }
      }
      return Map.unmodifiable(result);
    } catch (_) {
      return const {};
    }
  }

  Future<void> _writeModules(List<SourceModule> modules) => files.writeAtomic(
    _modulesFile,
    const JsonEncoder.withIndent('  ')
        .convert({
          'format': _format,
          'version': _version,
          'modules': <Object?>[],
        })
        .replaceFirst(
          '"modules": []',
          '"modules": ${jsonEncode(modules.map((module) => module.toJson()).toList())}',
        ),
  );

  Future<void> _writeTrust(
    Map<String, SourceModuleTrustDecision> trust,
  ) => files.writeAtomic(
    _trustFile,
    const JsonEncoder.withIndent('  ')
        .convert({
          'format': _trustFormat,
          'version': _version,
          'decisions': <String, Object?>{},
        })
        .replaceFirst(
          '"decisions": {}',
          '"decisions": ${jsonEncode(trust.map((key, value) => MapEntry(key, value.toJson())))}',
        ),
  );
}
