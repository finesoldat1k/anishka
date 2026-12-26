import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/models/theme_palette.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/services/text_file_service.dart';
import 'package:anishka/data/storage/app_backup_service.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/theme_repository.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:anishka/ui/settings/models/backup_import_mode.dart';
import 'package:anishka/utils/errors.dart';

enum _Transfer { data, config, theme, sourceModule }

class SettingsViewModel extends ViewModel {
  SettingsViewModel({
    required this._services,
    required this._settings,
    required this._backup,
    this._files = const TextFileService(),
  });

  final AppServices _services;
  final AppSettingsStore _settings;
  final AppBackupService _backup;
  final TextFileService _files;
  final Set<_Transfer> _transfers = {};
  CacheStats _stats = CacheStats.empty;
  bool _loadingStats = true;
  bool _clearing = false;

  CacheStats get stats => _stats;
  bool get loadingStats => _loadingStats;
  bool get clearing => _clearing;
  bool get transferringData => _transfers.contains(_Transfer.data);
  bool get transferringConfig => _transfers.contains(_Transfer.config);
  bool get transferringTheme => _transfers.contains(_Transfer.theme);
  bool get transferringSourceModule =>
      _transfers.contains(_Transfer.sourceModule);

  Future<void> refreshStats() async {
    if (isDisposed) return;
    final generation = beginRequest();
    CacheStats stats;
    try {
      stats = await _services.cacheStats();
    } catch (_) {
      stats = CacheStats.empty;
    }
    if (!isCurrentRequest(generation)) return;
    _stats = stats;
    _loadingStats = false;
    notifyChanges();
  }

  Future<void> clearCache() async {
    if (isDisposed || _clearing) return;
    _clearing = true;
    notifyChanges();
    try {
      await _services.clearCache();
      await refreshStats();
      publishNotice('кэш очищен');
    } catch (error) {
      publishNotice(userMessage(error));
    } finally {
      _clearing = false;
      notifyChanges();
    }
  }

  Future<void> _transfer(
    _Transfer type,
    Future<String?> Function() operation,
  ) async {
    if (isDisposed || !_transfers.add(type)) return;
    notifyChanges();
    try {
      final message = await operation();
      if (message != null) publishNotice(message);
    } catch (error) {
      publishNotice(fileError(error));
    } finally {
      _transfers.remove(type);
      notifyChanges();
    }
  }

  String fileError(Object error) => switch (error) {
    FormatException(:final message) => message.toLowerCase(),
    UnsupportedError() => 'выбор файлов недоступен на этой платформе',
    _ => userMessage(error).toLowerCase(),
  };

  Future<void> exportBackup() => _transfer(_Transfer.data, () async {
    final saved = await _files.save(
      title: 'сохранить резервную копию',
      name: 'anishka-backup.json',
      contents: _backup.exportJson(),
      mimeType: 'application/json',
      maxBytes: maxBackupBytes,
      tooLargeMessage:
          'библиотека слишком велика для одного файла резервной копии.',
    );
    return saved ? 'резервная копия сохранена' : null;
  });

  Future<void> importBackup({
    required Future<BackupImportMode?> Function(BackupPreview preview)
    chooseMode,
    required Future<bool> Function() confirmReplace,
  }) => _transfer(_Transfer.data, () async {
    final file = await _files.pick(
      title: 'выбрать резервную копию',
      extensions: const ['json'],
      maxBytes: maxBackupBytes,
      tooLargeMessage: 'файл резервной копии превышает 8 мб.',
    );
    if (isDisposed || file == null) return null;
    final preview = BackupPreview.parse(file.contents);
    final mode = await chooseMode(preview);
    if (isDisposed || mode == null) return null;
    if (mode == BackupImportMode.replace) {
      final confirmed = await confirmReplace();
      if (isDisposed || !confirmed) return null;
    }
    await _backup.importJson(
      preview,
      replaceLibrary: mode == BackupImportMode.replace,
    );
    return 'резервная копия восстановлена';
  });

  Future<void> exportConfig() => _transfer(_Transfer.config, () async {
    final contents = await _backup.exportConfigJson();
    if (isDisposed) return null;
    final saved = await _files.save(
      title: 'сохранить конфигурацию',
      name: 'anishka-config.json',
      contents: contents,
      mimeType: 'application/json',
    );
    return saved ? 'конфигурация сохранена' : null;
  });

  Future<void> importConfig({
    required Future<bool> Function(AppConfigPreview preview) confirm,
  }) => _transfer(_Transfer.config, () async {
    final file = await _files.pick(
      title: 'выбрать конфигурацию анишки',
      extensions: const ['json'],
      maxBytes: maxBackupBytes,
      tooLargeMessage: 'файл конфигурации превышает 8 мб.',
    );
    if (isDisposed || file == null) return null;
    final preview = await _backup.previewConfig(file.contents);
    if (isDisposed) return null;
    final confirmed = await confirm(preview);
    if (isDisposed || !confirmed) return null;
    await _backup.importConfig(preview);
    return 'конфигурация применена';
  });

  Future<void> importTheme({
    required Future<String?> Function(AppThemeDefinition theme) chooseName,
  }) => _transfer(_Transfer.theme, () async {
    final file = await _files.pick(
      title: 'выбрать css-тему',
      extensions: const ['css'],
      maxBytes: 64 * 1024,
      tooLargeMessage: 'файл темы превышает 64 кб.',
    );
    if (isDisposed || file == null) return null;
    final theme = ThemeRepository.fromFile(file.name, file.contents);
    final name = await chooseName(theme);
    if (isDisposed || name == null) return null;
    await _settings.importCssTheme(name: name, css: file.contents);
    return 'тема «$name» применена';
  });

  Future<void> exportTheme() => _transfer(_Transfer.theme, () async {
    final theme = _settings.selectedTheme;
    final contents = theme.builtIn
        ? theme.palette.toCss(name: theme.name)
        : ThemeRepository.fileContents(theme);
    final saved = await _files.save(
      title: 'экспортировать css-тему',
      name: '${theme.id}.css',
      contents: contents,
      mimeType: 'text/css',
    );
    return saved ? 'css-тема сохранена' : null;
  });

  Future<void> removeTheme(String id) async {
    if (isDisposed) return;
    try {
      if (await _settings.removeCustomTheme(id)) publishNotice('тема удалена');
    } catch (error) {
      publishNotice(fileError(error));
    }
  }

  Future<void> importSourceModule() =>
      _transfer(_Transfer.sourceModule, () async {
        final file = await _files.pick(
          title: 'выбрать js-источник',
          extensions: const ['json'],
          maxBytes: 1024 * 1024,
          tooLargeMessage: 'пакет js-источника превышает 1 мб.',
        );
        if (isDisposed || file == null) return null;
        final module = await _services.installSourceModule(file.contents);
        return 'источник «${module.displayName.toLowerCase()}» установлен';
      });

  Future<void> removeSourceModule(String id) =>
      _transfer(_Transfer.sourceModule, () async {
        await _services.removeSourceModule(id);
        return 'внешний источник удалён';
      });

  Future<void> reloadSources() => _transfer(_Transfer.sourceModule, () async {
    await _services.reloadSourcePackages();
    return _services.sourceWarnings.isEmpty
        ? 'список источников обновлён'
        : 'при загрузке источников возникли ошибки';
  });

  Future<void> resetSourceUsage() =>
      _transfer(_Transfer.sourceModule, () async {
        await _services.resetSourceUsage();
        return 'статистика выбора источников сброшена';
      });
}
