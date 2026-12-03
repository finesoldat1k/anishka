import 'package:anishka/data/storage/app_config_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps existing stores usable during migration; production uses config.json.
class SettingsPersistence {
  SettingsPersistence(this.preferences, this.config);
  final SharedPreferences preferences;
  final AppConfigStore? config;

  Object? get(String key) =>
      config == null ? preferences.get(key) : config!.getValue(key);
  String? getString(String key) =>
      get(key) is String ? get(key) as String : null;
  bool? getBool(String key) => get(key) is bool ? get(key) as bool : null;
  int? getInt(String key) => get(key) is int ? get(key) as int : null;
  List<String>? getStringList(String key) =>
      get(key) is List ? (get(key) as List).cast<String>().toList() : null;
  Future<bool> setString(String key, String value) =>
      config?.setValue(key, value) ?? preferences.setString(key, value);
  Future<bool> setBool(String key, bool value) =>
      config?.setValue(key, value) ?? preferences.setBool(key, value);
  Future<bool> setInt(String key, int value) =>
      config?.setValue(key, value) ?? preferences.setInt(key, value);
  Future<bool> setDouble(String key, double value) =>
      config?.setValue(key, value) ?? preferences.setDouble(key, value);
  Future<bool> setStringList(String key, List<String> value) =>
      config?.setValue(key, List.of(value)) ??
      preferences.setStringList(key, value);
  Future<bool> remove(String key) =>
      config?.resetValue(key) ?? preferences.remove(key);
}
