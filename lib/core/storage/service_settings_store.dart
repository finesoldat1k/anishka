// Persists which metadata/source providers are enabled.
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_config_store.dart';
import 'settings_persistence.dart';

/// Persists which metadata/source providers are enabled.
///
/// Notifies listeners when toggles change so the UI can react.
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

  static const _metadataKey = 'enabled_metadata_providers';
  static const _sourcesKey = 'enabled_source_providers';
  static const _sourcesVersionKey = 'enabled_source_providers_version';
  static const _metadataOrderKey = 'anishka.sources.metadata.order.v1';
  static const _sourceOrderKey = 'anishka.sources.video.order.v1';

  /// Bump when the set of source providers changes.
  static const _sourcesVersion = 3;

  /// Providers that no longer exist; dropped from saved settings on upgrade.
  static const _removedSources = <String>{'anidub', 'yummyanime'};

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
    final list = _prefs.getStringList(_metadataKey);
    if (list == null) return Set.of(defaultMetadata);
    return list.toSet();
  }

  /// Get enabled source provider IDs.
  ///
  /// Saved settings are migrated in place when the provider set changes:
  /// removed providers are dropped and new ones are enabled.
  Set<String> getEnabledSources() {
    final list = _prefs.getStringList(_sourcesKey);
    if (list == null) return Set.of(defaultSources);

    final current = list.toSet();
    final version = config == null
        ? _prefs.getInt(_sourcesVersionKey) ?? 1
        : _sourcesVersion;
    if (version >= _sourcesVersion) return current;

    current.removeAll(_removedSources);
    // Do not resurrect providers for users who disabled everything.
    if (current.isNotEmpty) {
      if (version < 2) current.addAll({'kodik', 'hdrezka'});
      if (version < 3) current.add('sibnet');
    }

    _prefs.setStringList(_sourcesKey, current.toList());
    _prefs.setInt(_sourcesVersionKey, _sourcesVersion);
    return current;
  }

  /// Set enabled metadata provider IDs.
  Future<void> setEnabledMetadata(Set<String> ids) async {
    await _prefs.setStringList(_metadataKey, ids.toList());
    notifyListeners();
  }

  /// Set enabled source provider IDs.
  Future<void> setEnabledSources(Set<String> ids) async {
    await _prefs.setStringList(_sourcesKey, ids.toList());
    if (config == null) {
      await _prefs.setInt(_sourcesVersionKey, _sourcesVersion);
    }
    notifyListeners();
  }

  List<String> get metadataOrder =>
      _prefs.getStringList(_metadataOrderKey) ?? const [];
  List<String> get sourceOrder =>
      _prefs.getStringList(_sourceOrderKey) ?? const [];

  Map<String, Object?> toBackupJson() => {
    'metadataEnabled': getEnabledMetadata().toList()..sort(),
    'videoEnabled': getEnabledSources().toList()..sort(),
    'metadataOrder': metadataOrder,
    'videoOrder': sourceOrder,
  };

  Future<void> restoreBackup(Map<String, dynamic> settings) async {
    await setEnabledMetadata(
      (settings['metadataEnabled'] as List).cast<String>().toSet(),
    );
    await setEnabledSources(
      (settings['videoEnabled'] as List).cast<String>().toSet(),
    );
    await setMetadataOrder((settings['metadataOrder'] as List).cast<String>());
    await setSourceOrder((settings['videoOrder'] as List).cast<String>());
  }

  Future<void> setMetadataOrder(List<String> ids) async {
    await _prefs.setStringList(_metadataOrderKey, ids);
    notifyListeners();
  }

  Future<void> setSourceOrder(List<String> ids) async {
    await _prefs.setStringList(_sourceOrderKey, ids);
    notifyListeners();
  }

  /// Toggle a metadata provider.
  Future<void> toggleMetadata(String id, bool enabled) async {
    final current = getEnabledMetadata();
    if (enabled) {
      current.add(id);
    } else {
      current.remove(id);
    }
    await setEnabledMetadata(current);
  }

  /// Toggle a source provider.
  Future<void> toggleSource(String id, bool enabled) async {
    final current = getEnabledSources();
    if (enabled) {
      current.add(id);
    } else {
      current.remove(id);
    }
    await setEnabledSources(current);
  }

  /// Reset to defaults.
  Future<void> reset() async {
    await _prefs.remove(_metadataKey);
    await _prefs.remove(_sourcesKey);
    if (config == null) await _prefs.remove(_sourcesVersionKey);
    await _prefs.remove(_metadataOrderKey);
    await _prefs.remove(_sourceOrderKey);
    notifyListeners();
  }
}
