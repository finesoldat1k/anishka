import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_package.dart';
import 'package:anishka/data/storage/app_data_files.dart';
import 'package:anishka/utils/json_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Persistent store for installed source packages and their trust decisions.
class SourceModuleStore extends ChangeNotifier {
  SourceModuleStore(this.files, {this.sourceAssets});

  static const _modulesFile = 'source-modules/index.json';
  static const _trustFile = 'source-modules/trust.json';
  static const _format = 'anishka.source-modules';
  static const _trustFormat = 'anishka.source-module-trust';
  static const _version = 1;

  final AppDataFiles files;
  final AssetBundle? sourceAssets;
  final _watchers = <String?, StreamSubscription<void>>{};
  Timer? _debounce;
  bool _disposed = false;
  final _startupWarnings = <String>[];
  List<String> _warnings = const [];
  List<SourcePackage> _packages = const [];
  final _originals = <String, SourceModule>{};
  List<SourceModule> _active = const [];
  List<SourceModule> _modules = const [];
  List<SourceModule> _bundledModules = const [];
  Map<String, SourceModuleTrustDecision> _trust = const {};
  Future<void>? _initialization;
  Future<void> _pending = Future.value();

  String get directory => files.pathFor('sources');
  List<SourcePackage> get packages {
    if (files is SourcePackageFiles || _modules.isEmpty) return _packages;
    return List.unmodifiable([
      ..._packages,
      for (final module in _modules)
        if (!_originals.containsKey(module.id))
          SourcePackage.fromImport(module),
    ]);
  }

  List<String> get warnings => _warnings;
  int _revision = 0;
  int get revision => _revision;

  List<SourceModule> get modules {
    if (files is SourcePackageFiles) return _active;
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

  List<SourceModule> get installedModules => files is SourcePackageFiles
      ? List.unmodifiable(_active.where((module) => !isBundled(module)))
      : List.unmodifiable(_modules);
  List<SourceModule> get importedModules => List.unmodifiable(_modules);
  List<SourceModule> get bundledModules => List.unmodifiable(_bundledModules);

  bool isBundled(SourceModule module) => _bundledModules.any(
    (bundled) =>
        identical(bundled, module) ||
        bundled.id == module.id && bundled.fingerprint == module.fingerprint,
  );

  bool isCurrent(SourceModule module) => modules.contains(module);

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

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    _modules = await _readModules();
    _trust = await _readTrust();
    final assets = sourceAssets;
    final disk = files;
    if (assets != null) {
      try {
        final contents = <String, String>{};
        final bundled = await SourcePackage.read(
          folder: SourcePackage.bundledId,
          readFile: (filename) async => contents[filename] = await assets
              .loadString('assets/source_modules/$filename'),
          warnings: _startupWarnings,
        );
        for (final module in bundled.modules) {
          _originals[module.id] = module;
        }
        if (disk is SourcePackageFiles) {
          await disk.createSourcePackage(bundled.id, contents);
        } else {
          _packages = [bundled];
          _bundledModules = bundled.modules;
        }
      } catch (_) {
        _startupWarnings.add('anishka: не удалось подготовить базовый пакет.');
      }
    }
    if (disk is SourcePackageFiles) {
      await _migrateImports(disk);
      await _scan(disk);
    } else {
      _warnings = List.unmodifiable(_startupWarnings);
    }
  }

  Future<void> _migrateImports(SourcePackageFiles disk) async {
    if (_modules.isEmpty) return;
    final pending = <SourceModule>[];
    for (final module in _modules) {
      try {
        if (module.id == SourcePackage.bundledId ||
            _originals.containsKey(module.id)) {
          throw const FormatException('id занят');
        }
        final contents = SourcePackage.forImport(module);
        if (!await disk.createSourcePackage(module.id, contents)) {
          // An interrupted migration can leave the new package and old index.
          for (final entry in contents.entries) {
            if (await disk.readSourceFile(module.id, entry.key) !=
                entry.value) {
              throw const FormatException('папка уже существует');
            }
          }
        }
      } catch (_) {
        pending.add(module);
        _startupWarnings.add(
          '${module.id}: не удалось перенести старый json-модуль.',
        );
      }
    }
    if (pending.length == _modules.length) return;
    try {
      if (pending.isEmpty) {
        await files.delete(_modulesFile);
      } else {
        await _writeModules(pending);
      }
    } catch (_) {
      _startupWarnings.add('не удалось обновить прежний список json-модулей.');
    }
  }

  Future<void> reload() => _mutate(() async {
    final disk = files;
    if (disk is SourcePackageFiles) await _scan(disk);
  });

  Future<void> _scan(
    SourcePackageFiles disk, {
    SourceModule? installing,
  }) async {
    final warnings = [..._startupWarnings];
    final packages = <SourcePackage>[];
    final active = <String, SourceModule>{};
    final previous = {for (final module in _active) module.id: module};
    final builtIns = <SourceModule>[];
    final imports = <SourceModule>[];
    try {
      final folders = await disk.listSourcePackages();
      if (folders.remove(SourcePackage.bundledId)) {
        folders.insert(0, SourcePackage.bundledId);
      }
      await _watch(disk, folders);
      for (final folder in folders) {
        try {
          final warningStart = warnings.length;
          final package = await SourcePackage.read(
            folder: folder,
            readFile: (file) => disk.readSourceFile(folder, file),
            warnings: warnings,
          );
          final loaded = <SourceModule>[];
          for (final module in package.modules) {
            final original = _originals[module.id];
            if (active.containsKey(module.id) ||
                original != null && folder != SourcePackage.bundledId) {
              warnings.add('$folder: id источника ${module.id} уже занят.');
              continue;
            }
            // Keep running operations alive across unrelated filesystem events.
            final old = installing?.id == module.id
                ? installing
                : previous[module.id];
            final current =
                old != null &&
                    old.fingerprint == module.fingerprint &&
                    old.homepage == module.homepage &&
                    old.description == module.description
                ? old
                : module;
            active[module.id] = current;
            loaded.add(current);
            if (original?.fingerprint == current.fingerprint) {
              builtIns.add(current);
            }
            if (package.imported) imports.add(current);
          }
          packages.add(
            package.withModules(loaded, warnings.skip(warningStart)),
          );
        } catch (error) {
          final message = error is FormatException
              ? error.message
              : 'ошибка чтения пакета.';
          warnings.add('$folder: $message');
        }
      }
    } catch (_) {
      warnings.add('не удалось прочитать папку sources.');
    }
    final changed = !listEquals(_active, active.values.toList());
    if (changed) _revision++;
    _active = List.unmodifiable(active.values);
    _bundledModules = List.unmodifiable(builtIns);
    _modules = List.unmodifiable(imports);
    _packages = List.unmodifiable(packages);
    _warnings = List.unmodifiable(warnings);
    if (!_disposed) notifyListeners();
  }

  Future<void> _watch(SourcePackageFiles disk, List<String> folders) async {
    final wanted = <String?>{null, ...folders};
    for (final folder in _watchers.keys.toSet().difference(wanted)) {
      await _watchers.remove(folder)?.cancel();
    }
    for (final folder in wanted) {
      if (_disposed || _watchers.containsKey(folder)) continue;
      _watchers[folder] = disk
          .watchSourceFolder(folder)
          .listen(
            (_) => _scheduleReload(),
            onError: (Object _) {
              if (_disposed) return;
              _warnings = [
                ..._warnings,
                'не удалось отслеживать ${folder ?? 'sources'}.',
              ];
              notifyListeners();
            },
            onDone: () => _watchers.remove(folder),
          );
    }
  }

  void _scheduleReload() {
    if (_disposed) return;
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(reload()),
    );
  }

  /// Wait for active scans and native directory handles before reopening or
  /// deleting the store. ChangeNotifier.dispose itself must be synchronous.
  Future<void> close() {
    if (!_disposed) dispose();
    return _pending;
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _pending = Future.wait<void>([
      // First-launch seeding and its scan run outside the mutation queue.
      ?_initialization,
      _pending,
      for (final subscription in _watchers.values) subscription.cancel(),
    ]);
    _watchers.clear();
    super.dispose();
  }

  // Atomic writes alone cannot prevent two concurrent read/modify/write
  // operations from overwriting each other's packages or trust decisions.
  Future<void> _mutate(Future<void> Function() operation) {
    final result = _pending.then((_) async {
      await initialize();
      await operation();
    });
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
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

  Future<void> install(SourceModule module) => _mutate(() async {
    if (module.id == SourcePackage.bundledId ||
        _originals.containsKey(module.id) ||
        _bundledModules.any((bundled) => bundled.id == module.id)) {
      throw const FormatException(
        'id занят встроенным источником; выберите другой id.',
      );
    }
    final disk = files;
    if (disk is SourcePackageFiles) {
      final contents = SourcePackage.forImport(module);
      final current = _modules
          .where((item) => item.id == module.id)
          .firstOrNull;
      if (current != null) {
        await _verifyImport(disk, current);
        for (final entry in contents.entries) {
          await disk.writeAtomic(
            'sources/${module.id}/${entry.key}',
            entry.value,
          );
        }
      } else if (_active.any((item) => item.id == module.id) ||
          !await disk.createSourcePackage(module.id, contents)) {
        throw const FormatException('папка или id источника уже заняты.');
      }
      await _scan(disk, installing: module);
      return;
    }
    final next = [
      for (final current in _modules)
        if (current.id != module.id) current,
      module,
    ]..sort((a, b) => a.id.compareTo(b.id));
    await _writeModules(next);
    _modules = List.unmodifiable(next);
    _revision++;
    if (!_disposed) notifyListeners();
  });

  Future<void> _verifyImport(
    SourcePackageFiles disk,
    SourceModule current,
  ) async {
    for (final entry in SourcePackage.forImport(current).entries) {
      if (await disk.readSourceFile(current.id, entry.key) != entry.value) {
        throw const FormatException(
          'пакет изменён вручную. проверьте папку sources.',
        );
      }
    }
  }

  Future<void> remove(String id) => _mutate(() async {
    final next = _modules.where((module) => module.id != id).toList();
    if (next.length == _modules.length) return;
    final disk = files;
    if (disk is SourcePackageFiles) {
      await _verifyImport(disk, _modules.firstWhere((item) => item.id == id));
    }
    if (_trust.containsKey(id)) {
      final trust = Map<String, SourceModuleTrustDecision>.of(_trust)
        ..remove(id);
      await _writeTrust(trust);
      _trust = Map.unmodifiable(trust);
    }
    if (disk is SourcePackageFiles) {
      await disk.delete('sources/$id/manifest.json');
      await disk.delete('sources/$id/$id.js');
      // Windows keeps a deleted directory pending while the watcher owns a
      // handle. Close it before removal so the next scan sees the real state.
      await _watchers.remove(id)?.cancel();
      try {
        await disk.removeEmptySourceFolder(id);
      } finally {
        await _scan(disk);
      }
      return;
    }
    await _writeModules(next);
    _modules = List.unmodifiable(next);
    _revision++;
    if (!_disposed) notifyListeners();
  });

  /// Returns null when the stored decision belongs to an older script.
  Future<bool?> trustFor(SourceModule module) async {
    await initialize();
    return switch (trustStatus(module)) {
      SourceModuleTrust.bundled || SourceModuleTrust.allowed => true,
      SourceModuleTrust.denied => false,
      SourceModuleTrust.undecided => null,
    };
  }

  /// Read the current decision without running the script or prompting.
  SourceModuleTrust trustStatus(SourceModule module) {
    if (isBundled(module)) return SourceModuleTrust.bundled;
    final decision = _trust[module.id];
    if (decision == null || decision.fingerprint != module.fingerprint) {
      return SourceModuleTrust.undecided;
    }
    return decision.allowed
        ? SourceModuleTrust.allowed
        : SourceModuleTrust.denied;
  }

  Future<void> saveTrust(SourceModule module, bool allowed) =>
      _mutate(() async {
        final trust = Map<String, SourceModuleTrustDecision>.of(_trust)
          ..[module.id] = SourceModuleTrustDecision(
            fingerprint: module.fingerprint,
            allowed: allowed,
          );
        await _writeTrust(trust);
        _trust = Map.unmodifiable(trust);
        if (!_disposed) notifyListeners();
      });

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

  Future<void> _writeModules(List<SourceModule> modules) {
    final data = jsonEncode({
      'format': _format,
      'version': _version,
      'modules': modules,
    });
    if (utf8.encode(data).length > 8 * 1024 * 1024) {
      throw const FormatException('хранилище js-источников превышает 8 мб.');
    }
    return files.writeAtomic(_modulesFile, data);
  }

  Future<void> _writeTrust(Map<String, SourceModuleTrustDecision> trust) =>
      files.writeAtomic(
        _trustFile,
        jsonEncode({
          'format': _trustFormat,
          'version': _version,
          'decisions': trust,
        }),
      );
}
