// Persists source-library selection frequency.
import 'dart:convert';

import 'package:anishka/data/storage/app_config_store.dart';
import 'package:anishka/data/storage/config_schema.dart';
import 'package:anishka/data/storage/settings_persistence.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps legacy backup fields readable; all registered services are available.
class ServiceSettingsStore extends ChangeNotifier {
  ServiceSettingsStore(SharedPreferences prefs, {this.config})
    : _prefs = SettingsPersistence(prefs, config) {
    config?.addListener(_onConfigChanged);
  }

  final SettingsPersistence _prefs;
  final AppConfigStore? config;
  int _configRevision = 0;

  void _onConfigChanged() {
    if (_configRevision == config!.revision) return;
    _configRevision = config!.revision;
    notifyListeners();
  }

  @override
  void dispose() {
    config?.removeListener(_onConfigChanged);
    super.dispose();
  }

  static const _sourceUsageKey = 'anishka.sources.video.usage.v1';

  /// Default enabled providers (all by default).
  static const defaultMetadata = <String>{'shikimori'};
  static const defaultSources = <String>{
    'anilibria',
    'yani',
    'kodik',
    'hdrezka',
    'animevost',
    'sameband',
    'anilibme',
    'sibnet',
  };

  /// Get enabled metadata provider IDs.
  Set<String> getEnabledMetadata() {
    return Set.of(defaultMetadata);
  }

  /// Video libraries are all available; saved legacy toggle lists are ignored.
  Set<String> getEnabledSources() => Set.of(defaultSources);

  Map<String, int> get sourceUsage {
    final raw = _prefs.get(_sourceUsageKey);
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (!validSourceUsage(decoded)) return {};
      return Map<String, int>.from(decoded as Map);
    } on FormatException {
      return {};
    }
  }

  Map<String, Object?> toBackupJson() => {
    'metadataEnabled': getEnabledMetadata().toList()..sort(),
    'videoEnabled': getEnabledSources().toList()..sort(),
    // Keep the source section compatible with existing backup files.
    'metadataOrder': <String>[],
    'videoOrder': <String>[],
    'videoUsage': sourceUsage,
  };

  Future<void> restoreBackup(Map<String, dynamic> settings) async {
    final rawUsage = settings['videoUsage'];
    if (rawUsage is Map) {
      await setSourceUsage({
        for (final entry in rawUsage.entries)
          if (entry.key is String && entry.value is int)
            entry.key as String: entry.value as int,
      });
    } else {
      await setSourceUsage(const {});
    }
  }

  Future<void> setSourceUsage(Map<String, int> usage) async {
    final safe = Map<String, int>.of(usage);
    if (!validSourceUsage(safe)) {
      throw const FormatException('частота выбора источников повреждена.');
    }
    final saved =
        await (config?.setValue(_sourceUsageKey, safe) ??
            _prefs.setString(_sourceUsageKey, jsonEncode(safe)));
    notifyListeners();
    if (!saved) {
      throw StateError('не удалось сохранить статистику источников.');
    }
  }

  Future<void> recordSourceSelection(String id) async {
    if (id.isEmpty || id.length > 100) return;
    final usage = sourceUsage;
    if (usage.length >= 100 && !usage.containsKey(id)) return;
    usage[id] = ((usage[id] ?? 0) + 1).clamp(0, 1000000000);
    await setSourceUsage(usage);
  }

  /// Reset to defaults.
  Future<void> reset() async {
    await _prefs.remove('anishka.sources.video.order.v1');
    await _prefs.remove(_sourceUsageKey);
    notifyListeners();
  }
}
