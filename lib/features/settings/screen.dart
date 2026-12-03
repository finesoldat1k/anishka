import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/cache/cache_service.dart';
import '../../core/services/app_services.dart';
import '../../core/storage/app_backup_service.dart';
import '../../core/storage/app_settings_store.dart';
import '../../core/storage/library_store.dart';
import '../../core/storage/playback_settings_store.dart';
import '../../core/storage/theme_repository.dart';
import '../../core/theme/app_scroll_behavior.dart';
import '../../core/theme/theme_palette.dart';
import '../../core/utils/errors.dart';
import '../../ui/widgets/app_page.dart';
import 'widgets/backup_preview.dart';
import 'widgets/config_preview.dart';
import 'widgets/content.dart';
import 'widgets/layout.dart';
import 'widgets/sections.dart';
import 'widgets/theme_editor.dart';
import 'widgets/theme_import.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _tabController;
  final ScrollController _scroll = AppWheelScrollController();
  int _selectedIndex = 0;
  CacheStats _stats = CacheStats.empty;
  bool _loadingStats = true;
  bool _clearing = false;
  bool _transferringData = false;
  bool _transferringConfig = false;
  bool _transferringTheme = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: settingsSections.length,
      vsync: this,
    );
    _tabController.addListener(_changeSection);
    WidgetsBinding.instance.addObserver(this);
    _refreshStats();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _scroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _changeSection() {
    if (_selectedIndex == _tabController.index) return;
    FocusScope.of(context).unfocus();
    setState(() => _selectedIndex = _tabController.index);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<AppSettingsStore>().themeRepository?.reload();
    }
  }

  Future<void> _refreshStats() async {
    CacheStats stats;
    try {
      stats = await context.read<AppServices>().cacheStats();
    } catch (_) {
      stats = CacheStats.empty;
    }
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _loadingStats = false;
    });
  }

  Future<void> _clearCache() async {
    if (_clearing) return;
    setState(() => _clearing = true);
    try {
      await context.read<AppServices>().clearCache();
      await _refreshStats();
      if (mounted) _showSnack('кэш очищен');
    } catch (error) {
      if (mounted) _showSnack(userMessage(error));
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message.toLowerCase()),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  AppBackupService _backupService() => AppBackupService(
    library: context.read<LibraryStore>(),
    appearance: context.read<AppSettingsStore>(),
    playback: context.read<PlaybackSettingsStore>(),
    services: context.read<AppServices>(),
  );

  String _fileError(Object error) => switch (error) {
    FormatException(:final message) => message.toLowerCase(),
    UnsupportedError() => 'выбор файлов недоступен на этой платформе',
    _ => userMessage(error).toLowerCase(),
  };

  Future<void> _exportBackup() async {
    if (_transferringData) return;
    setState(() => _transferringData = true);
    try {
      final bytes = Uint8List.fromList(
        utf8.encode(_backupService().exportJson()),
      );
      if (bytes.length > maxBackupBytes) {
        throw const FormatException(
          'библиотека слишком велика для одного файла резервной копии.',
        );
      }
      final output = await FilePicker.saveFile(
        dialogTitle: 'сохранить резервную копию',
        fileName: 'anishka-backup.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (!mounted || output == null) return;
      _showSnack('резервная копия сохранена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringData = false);
    }
  }

  Future<void> _importBackup() async {
    if (_transferringData) return;
    setState(() => _transferringData = true);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'выбрать резервную копию',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final length = await file.length();
      if (length != null && length > maxBackupBytes) {
        throw const FormatException('файл резервной копии превышает 8 мб.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > maxBackupBytes) {
        throw const FormatException('файл резервной копии превышает 8 мб.');
      }
      final preview = BackupPreview.parse(utf8.decode(bytes));
      if (!mounted) return;
      final mode = await showDialog<BackupImportMode>(
        context: context,
        builder: (context) => BackupPreviewDialog(preview: preview),
      );
      if (!mounted || mode == null) return;
      if (mode == BackupImportMode.replace) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('заменить библиотеку?'),
            content: const Text(
              'текущие списки и прогресс просмотра будут заменены данными файла. '
              'настройки приложения также будут восстановлены из копии.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('заменить библиотеку'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      await _backupService().importJson(
        preview,
        replaceLibrary: mode == BackupImportMode.replace,
      );
      if (mounted) _showSnack('резервная копия восстановлена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringData = false);
    }
  }

  Future<void> _exportConfig() async {
    if (_transferringConfig) return;
    setState(() => _transferringConfig = true);
    try {
      final bytes = Uint8List.fromList(
        utf8.encode(await _backupService().exportConfigJson()),
      );
      final output = await FilePicker.saveFile(
        dialogTitle: 'сохранить конфигурацию',
        fileName: 'anishka-config.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (!mounted || output == null) return;
      _showSnack('конфигурация сохранена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringConfig = false);
    }
  }

  Future<void> _importConfig() async {
    if (_transferringConfig) return;
    final backup = _backupService();
    setState(() => _transferringConfig = true);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'выбрать конфигурацию анишки',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final length = await file.length();
      if (length != null && length > maxBackupBytes) {
        throw const FormatException('файл конфигурации превышает 8 мб.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > maxBackupBytes) {
        throw const FormatException('файл конфигурации превышает 8 мб.');
      }
      final preview = await backup.previewConfig(utf8.decode(bytes));
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => ConfigPreviewDialog(preview: preview),
      );
      if (!mounted || confirmed != true) return;
      await backup.importConfig(preview);
      if (mounted) _showSnack('конфигурация применена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringConfig = false);
    }
  }

  Future<void> _importTheme() async {
    if (_transferringTheme) return;
    setState(() => _transferringTheme = true);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'выбрать css-тему',
        type: FileType.custom,
        allowedExtensions: const ['css'],
      );
      if (file == null) return;
      final length = await file.length();
      if (length != null && length > 64 * 1024) {
        throw const FormatException('файл темы превышает 64 кб.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 64 * 1024) {
        throw const FormatException('файл темы превышает 64 кб.');
      }
      final css = utf8.decode(bytes);
      final importedTheme = ThemeRepository.fromFile(file.name, css);
      if (!mounted) return;
      final name = await showDialog<String>(
        context: context,
        builder: (context) => ThemeImportPreviewDialog(
          initialName: importedTheme.name,
          palette: importedTheme.palette,
        ),
      );
      if (!mounted || name == null) return;
      await context.read<AppSettingsStore>().importCssTheme(
        name: name,
        css: css,
      );
      if (mounted) _showSnack('тема «$name» применена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringTheme = false);
    }
  }

  Future<void> _exportTheme() async {
    if (_transferringTheme) return;
    setState(() => _transferringTheme = true);
    try {
      final theme = context.read<AppSettingsStore>().selectedTheme;
      final css = theme.builtIn
          ? theme.palette.toCss(name: theme.name)
          : ThemeRepository.fileContents(theme);
      final output = await FilePicker.saveFile(
        dialogTitle: 'экспортировать css-тему',
        fileName: '${theme.id}.css',
        bytes: Uint8List.fromList(utf8.encode(css)),
        mimeType: 'text/css',
      );
      if (!mounted || output == null) return;
      _showSnack('css-тема сохранена');
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    } finally {
      if (mounted) setState(() => _transferringTheme = false);
    }
  }

  Future<void> _removeSelectedTheme() async {
    final settings = context.read<AppSettingsStore>();
    final theme = settings.selectedTheme;
    if (theme.builtIn) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('удалить тему?'),
        content: Text(
          'тема «${theme.name.toLowerCase()}» будет удалена с этого устройства.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('удалить'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      if (await settings.removeCustomTheme(theme.id) && mounted) {
        _showSnack('тема удалена');
      }
    } catch (error) {
      if (mounted) _showSnack(_fileError(error));
    }
  }

  Future<void> _editTheme({bool edit = false, bool create = false}) async {
    final settings = context.read<AppSettingsStore>();
    try {
      final result = await showDialog<AppThemeDefinition>(
        context: context,
        barrierDismissible: false,
        builder: (context) => ThemeEditor(
          settings: settings,
          base: create ? AppThemeDefinition.graphite : settings.selectedTheme,
          edit: edit,
        ),
      );
      if (mounted && result != null) {
        _showSnack('тема «${result.name}» сохранена');
      }
    } finally {
      settings.previewTheme(null);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettingsStore>();
    final services = context.watch<AppServices>();
    final playback = context.watch<PlaybackSettingsStore>();
    final reset = switch (_selectedIndex) {
      0 => (settings.resetAppearance, 'сбросить вид'),
      2 => (playback.resetVideo, 'сбросить видео'),
      3 => (playback.resetAudio, 'сбросить аудио'),
      4 => (playback.resetSubtitles, 'сбросить субтитры'),
      5 => (playback.resetPlayback, 'сбросить воспроизведение'),
      _ => (null, null),
    };
    return AppPage(
      onBack: _back,
      child: SafeArea(
        child: SettingsLayout(
          sections: settingsSections,
          index: _selectedIndex,
          tabs: _tabController,
          scroll: _scroll,
          onReset: reset.$1,
          resetLabel: reset.$2,
          resetEnabled: _selectedIndex != 0 || !settings.isAppearanceDefault,
          child: SettingsContent(
            index: _selectedIndex,
            settings: settings,
            playback: playback,
            services: services,
            stats: _stats,
            loadingStats: _loadingStats,
            clearing: _clearing,
            transferringData: _transferringData,
            transferringConfig: _transferringConfig,
            transferringTheme: _transferringTheme,
            onClearCache: _clearCache,
            onExportBackup: _exportBackup,
            onImportBackup: _importBackup,
            onExportConfig: _exportConfig,
            onImportConfig: _importConfig,
            onImportTheme: _importTheme,
            onExportTheme: _exportTheme,
            onRemoveTheme: _removeSelectedTheme,
            onCreateTheme: () => _editTheme(create: true),
            onCloneTheme: _editTheme,
            onEditTheme: () => _editTheme(edit: true),
          ),
        ),
      ),
    );
  }
}
